#!/bin/bash
set -e

echo ">>> 🚀 Iniciando Setup: Ambiente de Desenvolvimento PBS-NAS (Hybrid Rust/Python logic)..."

# 1. PREPARAÇÃO DA "BIBLIOTECA DE REFERÊNCIA" (O Cérebro Local)
mkdir -p references
cd references

echo ">>> [1/4] Baixando a 'Verdade' (Lógica do TrueNAS Scale)..."
# Clonamos apenas o último commit para ser rápido (--depth 1)
git clone --depth 1 https://github.com/truenas/middleware.git || echo "Aviso: Falha ao clonar middleware"

echo ">>> [2/4] Baixando o ecossistema Proxmox (Para macros e tipos)..."
git clone --depth 1 https://git.proxmox.com/git/proxmox.git || echo "Aviso: Falha ao clonar proxmox lib"
git clone --depth 1 https://git.proxmox.com/git/proxmox-backup.git || echo "Aviso: Falha ao clonar pbs core"
git clone --depth 1 https://git.proxmox.com/git/proxmox-fuse.git || echo "Aviso: Falha ao clonar fuse"
cd ..

# 2. SCAFFOLDING DO PROJETO (Sua base existente)
echo ">>> [3/4] Criando estrutura de pastas do PBS..."
mkdir -p src/api2/config
mkdir -p src/config
mkdir -p src/tools

echo ">>> [4/4] Injetando código base existente..."

# --- Injeção: src/config/samba.rs (Seu código Rust já validado) ---
cat <<'EOF' > src/config/samba.rs
use std::sync::LazyLock;
use anyhow::{Result, Error};
use serde::{Deserialize, Serialize};
use proxmox_schema::{api, ApiType, Schema, StringSchema, Updater};
use proxmox_section_config::{SectionConfig, SectionConfigData, SectionConfigPlugin};
use std::path::Path;
use pbs_api_types::PROXMOX_SAFE_ID_FORMAT;

// MOCK: Imports para compilação isolada na VM do agente
pub mod mock_sys {
    pub fn file_read_optional_string(_p: &str) -> Result<Option<String>, anyhow::Error> { Ok(None) }
    pub fn replace_file(_p: &str, _d: &[u8], _o: impl Any, _b: bool) -> Result<(), anyhow::Error> { Ok(()) }
    pub trait Any {}
    impl Any for super::CreateOptions {}
}
use mock_sys::*;
pub struct CreateOptions;
impl CreateOptions { pub fn new() -> Self { Self } }

pub static CONFIG: LazyLock<SectionConfig> = LazyLock::new(init);

fn init() -> SectionConfig {
    let mut config = SectionConfig::new(&SAMBA_SHARE_ID_SCHEMA);
    let samba_share_schema = match &SambaShare::API_SCHEMA {
        Schema::Object(schema) => schema,
        _ => unreachable!(),
    };
    let plugin = SectionConfigPlugin::new(
        "samba-share".to_string(),
        Some("name".to_string()),
        samba_share_schema as &(dyn proxmox_schema::ObjectSchemaType + Send + Sync),
    );
    config.register_plugin(plugin);
    config
}

pub const SAMBA_SHARE_ID_SCHEMA: Schema = StringSchema::new("Samba Share Identifier")
    .format(&PROXMOX_SAFE_ID_FORMAT)
    .min_length(1)
    .max_length(64)
    .schema();

#[api(
    properties: {
        name: { schema: SAMBA_SHARE_ID_SCHEMA },
        path: { type: String },
        comment: { type: String, optional: true },
    },
)]
#[derive(Serialize, Deserialize, Updater, Clone, Debug)]
#[serde(rename_all = "kebab-case")]
pub struct SambaShare {
    #[updater(skip)]
    pub name: String,
    pub path: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub comment: Option<String>,
}

pub fn generate_smb_conf_content(shares: &[SambaShare]) -> String {
    let mut content = String::new();
    // BASEADO NO TEMPLATE DO TRUENAS SCALE
    content.push_str("[global]\n");
    content.push_str("    workgroup = WORKGROUP\n");
    content.push_str("    server string = Proxmox Backup NAS\n");
    content.push_str("    security = user\n");
    content.push_str("    use sendfile = yes\n");
    content.push_str("    # VFS Objects Críticos para Apple/Windows\n");
    content.push_str("    vfs objects = fruit streams_xattr acl_xattr\n");
    content.push_str("    fruit:metadata = stream\n");
    content.push_str("    fruit:model = MacSamba\n");
    content.push_str("\n");

    for share in shares {
        content.push_str(&format!("[{}]\n", share.name));
        content.push_str(&format!("    path = {}\n", share.path));
        content.push_str("    inherit acls = yes\n");
    }
    content
}
EOF

# --- Injeção: src/tools/zfs_helper.rs (Implementação final do Jules) ---
cat <<'EOF' > src/tools/zfs_helper.rs
use std::process::Command;
use anyhow::{bail, Context, Result};

/// Helper para aplicar flags de compatibilidade Windows/NFSv4 em Datasets ZFS.
/// Baseado na lógica do TrueNAS Scale (Linux), mas adaptado para Proxmox (Debian/ZoL).
///
/// Diretiva de Adaptação:
/// - acltype=posixacl (Substitui nfsv4 do TrueNAS para compatibilidade Linux/Samba padrão)
/// - xattr=sa (Performance)
/// - aclinherit=passthrough (Lógica original do TrueNAS)
pub fn apply_zfs_nas_flags(dataset: &str) -> Result<()> {
    let output = Command::new("zfs")
        .arg("set")
        .arg("acltype=posixacl")
        .arg("xattr=sa")
        .arg("aclinherit=passthrough")
        .arg(dataset)
        .output()
        .with_context(|| format!("Falha ao executar comando zfs set para o dataset '{}'", dataset))?;

    if !output.status.success() {
        let error_msg = String::from_utf8_lossy(&output.stderr);
        bail!("Erro ao configurar flags ZFS no dataset '{}': {}", dataset, error_msg.trim());
    }

    Ok(())
}
EOF

echo ">>> ✅ Setup concluído! O repositório TrueNAS Middleware está disponível em 'references/middleware'."
