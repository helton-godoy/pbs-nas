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
