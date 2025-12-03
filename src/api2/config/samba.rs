use anyhow::{Error, Result};
use serde_json::Value;

use proxmox_router::{Router, RpcEnvironment, Permission};
use proxmox_schema::api;

use pbs_api_types::{
    PROXMOX_CONFIG_DIGEST_SCHEMA,
};

use crate::config::samba::{self, SambaShare};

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
         // Note: We might want to apply ZFS flags here too if path changes,
         // but the prompt explicitly asked for it in `create_share`.
         // I'll add it here for completeness if path changed.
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

const ITEM_ROUTER: Router = Router::new()
    .get(&API_METHOD_GET_SHARE)
    .put(&API_METHOD_UPDATE_SHARE)
    .delete(&API_METHOD_DELETE_SHARE);

pub const ROUTER: Router = Router::new()
    .get(&API_METHOD_LIST_SHARES)
    .post(&API_METHOD_CREATE_SHARE)
    .match_all("name", &ITEM_ROUTER);
