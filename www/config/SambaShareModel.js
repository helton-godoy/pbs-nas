Ext.define('PBS.config.SambaShareModel', {
    extend: 'Ext.data.Model',
    fields: [
        'name', 'path', 'comment',
        { name: 'digest', type: 'string' }
    ],
    idProperty: 'name',
    proxy: {
        type: 'proxmox',
        url: '/api2/json/config/samba',
    },
});
