use proxmox_router::{Router, list_subdirs_api_method, SubdirMap};
use proxmox_sys::sortable;

pub mod samba;

#[sortable]
const SUBDIRS: SubdirMap = &[
    ("samba", &samba::ROUTER),
];

pub const ROUTER: Router = Router::new()
    .get(&list_subdirs_api_method!(SUBDIRS))
    .subdirs(SUBDIRS);
