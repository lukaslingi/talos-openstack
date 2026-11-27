# CI-Image für Woodpecker: Terraform, Ansible, talosctl, Helm, Git.
# Bauen aus dem Repo-Root:
#   docker build -f ci/Dockerfile -t registry.example.com/infra/talos-ci:2026.11 .
FROM python:3.13-slim

ARG TERRAFORM_VERSION=1.17.2
ARG TALOSCTL_VERSION=v1.14.7
ARG HELM_VERSION=v3.21.0

RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl unzip ca-certificates \
 && rm -rf /var/lib/apt/lists/*

RUN curl -fsSLo /tmp/terraform.zip \
      "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
 && unzip -q /tmp/terraform.zip terraform -d /usr/local/bin \
 && rm /tmp/terraform.zip

RUN curl -fsSLo /usr/local/bin/talosctl \
      "https://github.com/siderolabs/talos/releases/download/${TALOSCTL_VERSION}/talosctl-linux-amd64" \
 && chmod +x /usr/local/bin/talosctl

RUN curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" \
    | tar -xz -C /usr/local/bin --strip-components=1 linux-amd64/helm

COPY ansible/requirements.txt ansible/requirements.yml /tmp/
RUN pip install --no-cache-dir -r /tmp/requirements.txt \
 && ansible-galaxy collection install -r /tmp/requirements.yml -p /usr/share/ansible/collections
