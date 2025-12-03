Ext.define('PBS.config.SambaEditWindow', {
    extend: 'Proxmox.window.Edit',
    alias: 'widget.pbsSambaEditWindow',
    mixins: ['Proxmox.Mixin.CBind'],

    onlineHelp: 'samba_server', // Placeholder

    subject: gettext('Samba Share'),
    isAdd: true,

    items: [
        {
            xtype: 'inputpanel',
            items: [
                {
                    xtype: 'pmxDisplayEditField',
                    name: 'name',
                    fieldLabel: gettext('Share Name'),
                    allowBlank: false,
                    cbind: {
                        editable: '{isAdd}',
                    },
                },
                {
                    xtype: 'textfield',
                    name: 'path',
                    fieldLabel: gettext('Path'),
                    allowBlank: false,
                    emptyText: '/mnt/datastore/...',
                },
                {
                    xtype: 'textfield',
                    name: 'comment',
                    fieldLabel: gettext('Comment'),
                    allowBlank: true,
                },
            ],
        },
    ],
});
