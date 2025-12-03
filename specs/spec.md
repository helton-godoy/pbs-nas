# Especificação Técnica
## Backend
* Config Global: /etc/proxmox-backup/samba-global.cfg
* IDMAP Ranges:
    * Default (tdb): 100000-299999
    * Domain (rid): 3000000-9000000
## Frontend (ExtJS)
* Local: www/config/
* Componentes:
    * SambaGlobalView.js: Formulário com Workgroup, Description, Interface binding.
    * AdJoinWindow.js: Modal para user/password/realm.
    * SambaView.js: Deve evoluir para um TabPanel (Tabs: "Shares", "Global/AD").
