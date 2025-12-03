use std::process::Command;
use anyhow::{Error, Result, Context};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use proxmox_router::{Router, RpcEnvironment, Permission};
use proxmox_schema::api;

use pbs_api_types::{
    PROXMOX_CONFIG_DIGEST_SCHEMA,
};

use crate::config::samba::{self, SambaShare};
use crate::config::samba_global::{self, SambaGlobalConfig, SambaSecurityMode};

#[api(
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
        },
    },
    returns: {
        type: SambaShare,
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false), // Ajustar permissões reais
    },
)]
/// Get a single Samba share configuration.
pub fn get_share(name: String, _rpcenv: &mut dyn RpcEnvironment) -> Result<SambaShare, Error> {
    let (config, _digest) = samba::config()?;
    let share: SambaShare = config.lookup("samba-share", &name)?;
    Ok(share)
}

#[api(
    input: {
        properties: {},
    },
    returns: {
        description: "List of Samba shares.",
        type: Array,
        items: { type: SambaShare },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// List all Samba shares.
pub fn list_shares(_rpcenv: &mut dyn RpcEnvironment) -> Result<Vec<SambaShare>, Error> {
    let (config, _digest) = samba::config()?;
    let shares = config.convert_to_typed_array("samba-share")?;
    Ok(shares)
}

#[api(
    protected: true,
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
            path: {
                type: String,
                description: "Path to the directory to share.",
            },
            comment: {
                type: String,
                optional: true,
                description: "Comment for the share.",
            },
        },
    },
    returns: { type: String },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Create a new Samba share.
pub fn create_share(
    name: String,
    path: String,
    comment: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<String, Error> {
    let _lock = proxmox_sys::fs::lock_file(samba::SAMBA_CONFIG_FILENAME, None, Some(std::time::Duration::from_secs(5)))?;

    let (mut config, _digest) = samba::config()?;

    if config.sections.get(&name).is_some() {
        anyhow::bail!("Samba share '{}' already exists.", name);
    }

    // --- INTEGRATION: ZFS HELPER ---
    // Apply ZFS NAS flags to the dataset path.
    // If it fails (e.g. not a ZFS dataset), we log a warning but proceed.
    match crate::tools::zfs_helper::apply_zfs_nas_flags(&path) {
        Ok(_) => {},
        Err(e) => {
            eprintln!("Warning: Failed to apply ZFS NAS flags to '{}': {}", path, e);
            // We proceed as per requirement.
        }
    }
    // -------------------------------

    let share = SambaShare {
        name: name.clone(),
        path,
        comment,
    };

    config.set_data(&name, "samba-share", &share)?;

    samba::save_config(&config)?;
    samba::apply_config()?; // Apply immediately

    Ok(name)
}

#[api(
    protected: true,
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
            path: {
                type: String,
                optional: true,
            },
            comment: {
                type: String,
                optional: true,
            },
            delete: {
                description: "List of properties to delete.",
                type: Array,
                optional: true,
                items: {
                    type: String,
                    description: "Property name.",
                }
            },
            digest: {
                schema: PROXMOX_CONFIG_DIGEST_SCHEMA,
                optional: true,
            },
        },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Update a Samba share.
pub fn update_share(
    name: String,
    path: Option<String>,
    comment: Option<String>,
    delete: Option<Vec<String>>,
    digest: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<(), Error> {
    let _lock = proxmox_sys::fs::lock_file(samba::SAMBA_CONFIG_FILENAME, None, Some(std::time::Duration::from_secs(5)))?;

    let (mut config, expected_digest) = samba::config()?;

    if let Some(digest) = digest {
        let digest = proxmox_sys::hex_to_digest(&digest)?;
        crate::tools::detect_modified_configuration_file(&digest, &expected_digest)?;
    }

    let mut data: SambaShare = config.lookup("samba-share", &name)?;

    if let Some(delete) = delete {
        for prop in delete {
            match prop.as_str() {
                "comment" => data.comment = None,
                _ => anyhow::bail!("unknown property '{}'", prop),
            }
        }
    }

    if let Some(path) = path {
        data.path = path;
         match crate::tools::zfs_helper::apply_zfs_nas_flags(&data.path) {
            Ok(_) => {},
            Err(e) => eprintln!("Warning: Failed to apply ZFS NAS flags: {}", e),
        }
    }
    if let Some(comment) = comment {
        data.comment = Some(comment);
    }

    config.set_data(&name, "samba-share", &data)?;

    samba::save_config(&config)?;
    samba::apply_config()?;

    Ok(())
}

#[api(
    protected: true,
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
            digest: {
                schema: PROXMOX_CONFIG_DIGEST_SCHEMA,
                optional: true,
            },
        },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Delete a Samba share.
pub fn delete_share(
    name: String,
    digest: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<(), Error> {
    let _lock = proxmox_sys::fs::lock_file(samba::SAMBA_CONFIG_FILENAME, None, Some(std::time::Duration::from_secs(5)))?;

    let (mut config, expected_digest) = samba::config()?;

    if let Some(digest) = digest {
        let digest = proxmox_sys::hex_to_digest(&digest)?;
        crate::tools::detect_modified_configuration_file(&digest, &expected_digest)?;
    }

    if config.sections.remove(&name).is_none() {
        anyhow::bail!("Samba share '{}' does not exist.", name);
    }

    samba::save_config(&config)?;
    samba::apply_config()?;

    Ok(())
}

#[api(
    protected: true,
    input: {
        properties: {
            realm: { type: String, description: "Active Directory Realm (e.g. example.com)" },
            username: { type: String, description: "Domain Admin Username" },
            password: { type: String, description: "Domain Admin Password" },
            ou: { type: String, optional: true, description: "Target Organizational Unit" },
        },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Join Active Directory Domain.
pub fn join_domain(
    realm: String,
    username: String,
    password: String,
    ou: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<(), Error> {
    // 1. Executar net ads join
    let mut cmd = Command::new("net");
    cmd.arg("ads").arg("join");
    cmd.arg("-U").arg(format!("{}%{}", username, password));

    // We assume the machine hostname is already set correctly, or net ads join uses it.
    // TrueNAS passes `dnshostname=...` and potentially `createcomputer=...`
    // We stick to the minimal command requested: `net ads join -U username%password domain`
    // Wait, the task said: `net ads join -U username%password domain`
    // `net ads join` usually infers domain from smb.conf if present, or argument.
    // But we haven't updated smb.conf yet!
    // However, `net ads join` usually needs at least `realm` config or passed as arg.
    // I will pass the realm as an argument if supported or set it temporarily?
    // Actually, typical usage: `net ads join -U user%pass realm_name`
    cmd.arg(&realm);

    if let Some(ou_path) = ou {
        cmd.arg(format!("createcomputer={}", ou_path));
    }

    let output = cmd.output().with_context(|| "Failed to execute net ads join")?;

    if !output.status.success() {
        let error_msg = String::from_utf8_lossy(&output.stderr);
        anyhow::bail!("Domain join failed: {}", error_msg.trim());
    }

    // 2. Atualizar SambaGlobalConfig
    let mut global_config = samba_global::config()?;
    global_config.security = SambaSecurityMode::Ads;
    global_config.realm = Some(realm.clone());

    // Workgroup is typically derived from the domain. `net ads join` usually updates smb.conf if allowed,
    // but we manage smb.conf. We should try to guess the workgroup or just use the first part of the realm.
    // For now, let's derive it or keep existing if not sure.
    // TrueNAS gets it from `net ads info`.
    // Let's perform a simplistic derivation: split realm by dot, take first part, upper case.
    // This is often correct for simple setups.
    if let Some(short_domain) = realm.split('.').next() {
        global_config.workgroup = short_domain.to_uppercase();
    }

    samba_global::save_config(&global_config)?;

    // 3. Aplicar Config (Reload services)
    samba::apply_config()?;

    Ok(())
}

const ITEM_ROUTER: Router = Router::new()
    .get(&API_METHOD_GET_SHARE)
    .put(&API_METHOD_UPDATE_SHARE)
    .delete(&API_METHOD_DELETE_SHARE);

pub const ROUTER: Router = Router::new()
    .get(&API_METHOD_LIST_SHARES)
    .post(&API_METHOD_CREATE_SHARE)
    .post(&API_METHOD_JOIN_DOMAIN) // Register join route
    .match_all("name", &ITEM_ROUTER);
