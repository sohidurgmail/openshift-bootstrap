#!/bin/bash
set -euo pipefail

# ============================
# 🔧 User Configurable Variables
# ============================
OCP_CLIENT_VERSION="stable"      # Can be "stable" or "4.19.13"
OCP_INSTALL_VERSION="4.19.13"
CLUSTER_NAME="mycluster"
BASE_DOMAIN="example.com"
AWS_REGION="us-east-1"

INSTALL_DIR="${HOME}/ocp4-${CLUSTER_NAME}"
BACKUP_DIR="${HOME}/backup"

# ============================
# ⚙️ Functions
# ============================
download_oc_client() {
    echo "▶️ Downloading OpenShift Client..."
    wget -q https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/${OCP_CLIENT_VERSION}/openshift-client-linux-amd64-rhel9.tar.gz -O /tmp/oc-client.tar.gz
    tar -xzf /tmp/oc-client.tar.gz -C /usr/local/bin/
    oc version || true
}

download_installer() {
    echo "▶️ Downloading OpenShift Installer..."
    wget -q https://mirror.openshift.com/pub/openshift-v4/clients/ocp/${OCP_INSTALL_VERSION}/openshift-install-linux-${OCP_INSTALL_VERSION}.tar.gz -O /tmp/openshift-install.tar.gz
    tar -xzf /tmp/openshift-install.tar.gz -C /usr/local/bin/
    openshift-install version
}

setup_completion() {
    echo "▶️ Setting up bash completions..."
    oc completion bash > /etc/bash_completion.d/oc || true
    openshift-install completion bash > /etc/bash_completion.d/openshift-install || true
    source /etc/bash_completion || true
}

prepare_dirs() {
    echo "▶️ Preparing directories..."
    mkdir -p "${INSTALL_DIR}" "${BACKUP_DIR}"
}

aws_check() {
    echo "▶️ Validating AWS credentials..."
    aws sts get-caller-identity
}

generate_install_config() {
    if [[ ! -f "${INSTALL_DIR}/install-config.yaml" ]]; then
        echo "▶️ Creating install-config.yaml..."
        cat > "${INSTALL_DIR}/install-config.yaml" <<EOF
apiVersion: v1
baseDomain: ${BASE_DOMAIN}
metadata:
  name: ${CLUSTER_NAME}
platform:
  aws:
    region: ${AWS_REGION}
pullSecret: '$(cat ${HOME}/pull-secret.json)'
sshKey: '$(cat ${HOME}/.ssh/id_rsa.pub)'
EOF
    else
        echo "✅ install-config.yaml already exists, skipping."
    fi
}

backup_configs() {
    echo "▶️ Backing up install-config.yaml..."
    cp "${INSTALL_DIR}/install-config.yaml" "${BACKUP_DIR}/"
    cp -r "${INSTALL_DIR}" "${BACKUP_DIR}/ocp4-${CLUSTER_NAME}-backup-$(date +%Y%m%d%H%M%S)"
}

create_cluster() {
    echo "▶️ Launching OpenShift cluster installation..."
    openshift-install create cluster --dir="${INSTALL_DIR}" --log-level=debug
}

# ============================
# 🚀 Main
# ============================
download_oc_client
download_installer
setup_completion
prepare_dirs
aws_check
generate_install_config
backup_configs
create_cluster
