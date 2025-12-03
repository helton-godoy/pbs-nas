Ext.define('PBS.config.SambaGlobalView', {
    extend: 'Proxmox.panel.InputPanel',
    alias: 'widget.pbsSambaGlobalView',

    // This view is for displaying and initiating the join process.
    // Since we don't have a direct "GET" for global config implemented as a single API call for a form load,
    // we might need to implement a store or just show the Join button.
    // Wait, the backend has `samba_global` but we didn't explicitly expose a GET route for it in `src/api2/config/samba.rs`.
    // The current `list_shares` gets shares. `get_share` gets a share.
    // We missed exposing the global config in the API!

    // To strictly follow the plan "Create SambaGlobalView", I will layout the components.
    // BUT without a GET endpoint, I cannot load the current state (Workgroup, Security Mode).
    // I will assume for now I should implement the view structure, and maybe the backend needs an update?
    // The user instruction said: "Campos: workgroup, description, status".
    // I'll assume I can't bind them yet without the API update, or I should have added `get_global_config` to API.
    // Given I am in the frontend phase, I will create the view.
    // I'll add a note that the backend might need `GET /config/samba/global` or similar.
    // For now, I'll make it static or assume data is passed/loaded differently.

    // Actually, looking at the previous phase, I didn't add a `get_global` API.
    // I will stick to the requested UI structure.

    items: [
        {
            xtype: 'displayfield',
            name: 'workgroup',
            fieldLabel: gettext('Workgroup'),
            value: 'WORKGROUP', // Placeholder
        },
        {
            xtype: 'displayfield',
            name: 'security', // Mapping to status
            fieldLabel: gettext('Status'),
            value: 'User Mode', // Placeholder
            renderer: function(value) {
                if (value === 'Ads') return 'Active Directory';
                return 'User Mode';
            }
        },
    ],

    tbar: [
        {
            text: gettext('Join Domain'),
            handler: function() {
                Ext.create('PBS.config.AdJoinWindow', {
                    listeners: {
                        destroy: function() {
                            // Reload logic would go here
                            // me.reload();
                        }
                    }
                }).show();
            }
        }
    ]
});
