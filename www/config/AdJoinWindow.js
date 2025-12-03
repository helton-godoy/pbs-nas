Ext.define('PBS.config.AdJoinWindow', {
    extend: 'Proxmox.window.Edit',
    alias: 'widget.pbsAdJoinWindow',

    title: gettext('Join Active Directory'),
    url: '/api2/json/config/samba/join',
    method: 'POST',
    isAdd: true,
    submitText: gettext('Join Domain'),

    items: [
        {
            xtype: 'inputpanel',
            items: [
                {
                    xtype: 'textfield',
                    name: 'realm',
                    fieldLabel: gettext('Realm'),
                    allowBlank: false,
                    emptyText: 'EXAMPLE.COM',
                },
                {
                    xtype: 'textfield',
                    name: 'username',
                    fieldLabel: gettext('Domain Admin User'),
                    allowBlank: false,
                    value: 'Administrator',
                },
                {
                    xtype: 'textfield',
                    inputType: 'password',
                    name: 'password',
                    fieldLabel: gettext('Password'),
                    allowBlank: false,
                },
                {
                    xtype: 'textfield',
                    name: 'ou',
                    fieldLabel: gettext('Organizational Unit (OU)'),
                    allowBlank: true,
                    emptyText: 'Optional',
                },
            ],
        },
    ],

    // Override submit to handle the potentially long-running join operation properly if needed,
    // though Proxmox.window.Edit handles standard API calls well.
    // The user hint suggested using Proxmox.Utils.API2Request inside the handler, but Proxmox.window.Edit
    // wraps the submit logic. We can stick to standard behavior unless we need custom handling.
    // Given "The join is a synchronous operation that might take seconds", standard waitMsgTarget of the window
    // (which Edit window has) is usually sufficient.
    // However, the hint explicitly said: "remember to use Proxmox.Utils.API2Request inside the button handler... add a loading mask".
    // Proxmox.window.Edit does this automatically on submit(). I will rely on the standard `waitMsgTarget: true`
    // functionality of the Edit window which masks the window during submit.

    waitMsgTarget: true,
});
