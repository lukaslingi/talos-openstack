# Talos Linux auf OpenStack – Terraform · Ansible · Woodpecker

Rollt einen Kubernetes-Cluster mit [Talos Linux](https://www.talos.dev) per Terraform in OpenStack aus.
Ansible steuert Terraform, legt die erzeugten Zugänge **mit Ansible Vault verschlüsselt** im Git-Repo ab
und rollt anschließend die Cluster-Add-ons aus. Woodpecker führt alles aus.

## Ablauf

```
 PR öffnen ──► Woodpecker: lint + plan ──► Review/Merge ──► Woodpecker: apply ──► addons
                (ci/run.sh infra                             (ci/run.sh infra       (ci/run.sh addons)
                 -e tf_action=plan)                           -e tf_action=apply)
                                                                   │
                                     ┌─────────────────────────────┼──────────────────────────────┐
                                     ▼                             ▼                              ▼
                             OpenStack-Ressourcen        Terraform-State (S3)       group_vars/all/cluster_secrets.yml
                             VMs, LB, Netz, Image        primäre Quelle             (Ansible Vault) + cluster_info.yml
                             Talos-Bootstrap                                        → Commit "[skip ci]" ins Repo
```

| Werkzeug | Zuständig für |
|---|---|
| **Terraform** (`terraform/`) | Image, Netz, Security Group, Loadbalancer, VMs, Talos-Configs, etcd-Bootstrap |
| **Ansible** (`ansible/`) | Terraform aufrufen, Secrets in Vault ablegen, Helm-Add-ons, Talos-/K8s-Upgrades |
| **Woodpecker** (`.woodpecker/talos.yaml`) | Pipeline: Plan im PR, Apply nach Merge, manuelle Läufe |

Talos hat kein SSH. Ansible läuft deshalb nur lokal auf dem Woodpecker-Agent (`hosts: localhost`)
und spricht die Talos-API (`talosctl`) und die Kubernetes-API (`kubernetes.core`) an.

## Wo liegen welche Secrets?

| Secret | Ablage |
|---|---|
| Vault-Passwort | **einziges** Woodpecker-Secret: `ansible_vault_password` |
| OpenStack-Credentials, S3-Keys, Git-Push-Token, CCM-Credentials | `ansible/inventories/<env>/group_vars/all/vault.yml` (Vault, von euch gepflegt) |
| talosconfig, kubeconfig, Talos-Machine-Secrets, Machine-Configs | `ansible/inventories/<env>/group_vars/all/cluster_secrets.yml` (Vault, von der Pipeline geschrieben) |
| IPs, Versionen, Installer-Image | `ansible/inventories/<env>/group_vars/all/cluster_info.yml` (Klartext) |
| alles zusammen | Terraform-State im S3-Bucket (privat, mit Versionierung!) |

`cluster_secrets.yml` wird nur neu verschlüsselt, wenn sich der Inhalt wirklich geändert hat – sonst entsteht kein Commit.
`ci/check-vault.sh` lässt die Pipeline scheitern, falls eine Vault-Datei unverschlüsselt committet wurde.

## Repo-Struktur

```
terraform/                      Root-Modul (OpenStack + Talos)
  environments/prod/            terraform.tfvars, backend.hcl, patches/
  patches/{common,controlplane,worker}/*.yaml   Talos-Config-Patches
ansible/
  inventories/prod/group_vars/all/
    main.yml                    nicht-geheime Einstellungen, Add-ons
    vault.yml                   eure Secrets (verschlüsselt)
    cluster_secrets.yml         generiert, verschlüsselt
    cluster_info.yml            generiert, Klartext
  playbooks/
    infra.yml                   terraform plan/apply + Configs ablegen
    addons.yml                  CCM, Cinder-CSI, weitere Helm-Releases
    upgrade-talos.yml           Rolling-Upgrade Node für Node
    upgrade-k8s.yml             talosctl upgrade-k8s
  vault.example.yml             Vorlage für vault.yml
ci/
  run.sh                        Einstiegspunkt (Woodpecker + lokal)
  check-vault.sh                Schutz gegen unverschlüsselte Vault-Dateien
  Dockerfile                    CI-Image: Terraform, Ansible, talosctl, Helm
.woodpecker/talos.yaml          Pipeline
```

## Einrichtung

**1. CI-Image bauen** und in eure Registry pushen, Image-Name in `.woodpecker/talos.yaml` anpassen:
```bash
docker build -f ci/Dockerfile -t registry.example.com/infra/talos-ci:2026.11 .
docker push registry.example.com/infra/talos-ci:2026.11
```

**2. OpenStack vorbereiten**
```bash
openstack application credential create woodpecker-talos-prod   # für Terraform
openstack application credential create talos-prod-ccm          # für CCM/CSI im Cluster
openstack ec2 credentials create                                # S3-Zugang für den State
```
Bucket für den State anlegen, Versionierung aktivieren und `terraform/environments/prod/backend.hcl` ausfüllen.

**3. Vault anlegen**
```bash
cp ansible/vault.example.yml ansible/inventories/prod/group_vars/all/vault.yml
$EDITOR ansible/inventories/prod/group_vars/all/vault.yml
ansible-vault encrypt ansible/inventories/prod/group_vars/all/vault.yml
ln -s ../../ci/check-vault.sh .git/hooks/pre-commit              # empfohlen
```
`vault_git_push_token` braucht Schreibrecht auf das Repo (z. B. Fine-grained Token mit *Contents: write*).

**4. Terraform-Parameter** in `terraform/environments/prod/terraform.tfvars` setzen (Flavors, externes Netz, `admin_cidrs` inkl. Egress-IP des Woodpecker-Agents).

**5. Woodpecker**
- Repo aktivieren, Secret `ansible_vault_password` anlegen, verfügbar für die Events *push*, *pull_request*, *manual*.
- Der Agent muss die Talos-API (50000) der Nodes erreichen – am einfachsten läuft er im OpenStack-Projekt selbst. Alternativ Octavia mit Floating IP (siehe Tabelle unten).
- Schutz vor ungewolltem Apply: Branch-Protection auf `main` mit Pflicht-Review. Wer zusätzlich eine Freigabe in Woodpecker will, nutzt die Approval-Einstellung des Repos oder entfernt den `apply`-Schritt für `push` und applied nur manuell.

| Erreichbarkeit der Talos-API | Einstellung |
|---|---|
| Agent im Cluster-Netz / VPN | Default – private IPs |
| Agent außerhalb, Octavia vorhanden | `api_floating_ip = true` (Talos-API läuft über LB-FIP:50000) |
| Agent außerhalb, kein Octavia | `node_floating_ips = true` |

## Bedienung

**Normalfall:** Datei ändern → PR (Plan im Woodpecker-Log) → Merge → Apply + Add-ons.

**Manuell** (Woodpecker → *Run pipeline*, Variablen setzen):

| PLAYBOOK | PLAYBOOK_ARGS | Zweck |
|---|---|---|
| `infra` | `-e tf_action=plan` | nur Plan |
| `infra` | `-e tf_action=apply` | Apply ohne Merge |
| `addons` | | Add-ons neu ausrollen |
| `upgrade-talos` | (`-e force_upgrade=true`) | Talos-Rolling-Upgrade |
| `upgrade-k8s` | `-e kubernetes_target_version=1.35.1` | Kubernetes-Upgrade |

`TF_ENV` wählt die Umgebung (Default `prod`).

**Lokal:**
```bash
export ANSIBLE_VAULT_PASSWORD_FILE=~/.vault_pass_talos
ci/run.sh infra -e tf_action=plan
ansible-vault view ansible/inventories/prod/group_vars/all/cluster_secrets.yml   # Zugänge ansehen
```
kubeconfig / talosconfig lokal bekommen:
```bash
cd ansible
ansible localhost -m copy -a 'content={{ talos_kubeconfig }} dest=~/.kube/talos-prod mode=0600'
ansible localhost -m copy -a 'content={{ talos_talosconfig }} dest=~/.talos/config mode=0600'
```

## Day-2

- **Talos-Config ändern**: Patch unter `terraform/patches/` → PR → Merge. Terraform wendet ihn auf die laufenden Nodes an, die VMs bleiben.
- **Skalieren**: `worker_count` in `terraform.tfvars` ändern.
- **Talos-Upgrade**: `talos_version` erhöhen → Merge (neues Image, `install.image` in der Config) → manuell `PLAYBOOK=upgrade-talos`. Das Playbook upgradet Control-Planes, dann Worker, und wartet nach jedem Node auf `talosctl health`.
- **Kubernetes-Upgrade**: manuell `PLAYBOOK=upgrade-k8s`, danach `kubernetes_version` in `terraform.tfvars` nachziehen.
- **OpenStack-Integration**: `terraform/patches/common/10-external-cloud-provider.yaml.example` → `.yaml` umbenennen (am besten vor dem ersten Apply), dann in `main.yml` `addons_openstack_ccm: true` und `addons_cinder_csi: true` setzen.

## Hinweise

- `config_via_user_data = true` (Default): Die Machine-Config steht im Nova-user_data und ist für alle Projekt-Mitglieder mit Nova-Zugriff lesbar. Wer das nicht will, setzt `false` – dann muss der Agent die Nodes direkt erreichen.
- Image-Upload: Der OpenStack-Provider lädt `openstack-amd64.raw.xz` aus der Image Factory und entpackt es. Klappt das in eurer Cloud nicht, Image manuell hochladen und `image_id` setzen.
- `upgrade-talos.yml` erkennt den Versionsstand über `VERSION_ID` in `/etc/os-release` des Nodes. Bei einer reinen Schematic-Änderung (z. B. neue Extension) mit `-e force_upgrade=true` starten.
