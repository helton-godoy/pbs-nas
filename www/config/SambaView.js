Ext.define('PBS.config.SambaView', {
    extend: 'Ext.grid.GridPanel',
    alias: 'widget.pbsSambaView',

    stateful: true,
    stateId: 'grid-samba',

    title: gettext('Samba Shares'),

    controller: {
        xclass: 'Ext.app.ViewController',

        onAdd: function() {
            var me = this;
            Ext.create('PBS.config.SambaEditWindow', {
                method: 'POST',
                url: '/api2/json/config/samba',
                listeners: {
                    destroy: function() {
                        me.getView().getStore().reload();
                    },
                },
            }).show();
        },

        onEdit: function() {
            var me = this;
            var view = me.getView();
            var selection = view.getSelection();
            if (selection.length < 1) return;

            Ext.create('PBS.config.SambaEditWindow', {
                method: 'PUT',
                url: '/api2/json/config/samba/' + selection[0].data.name,
                name: selection[0].data.name,
                listeners: {
                    destroy: function() {
                        view.getStore().reload();
                    },
                },
                autoLoad: true,
            }).show();
        },
    },

    store: {
        model: 'PBS.config.SambaShareModel',
        autoLoad: true,
    },

    tbar: [
        {
            text: gettext('Add'),
            handler: 'onAdd',
        },
        '-',
        {
            xtype: 'proxmoxButton',
            text: gettext('Edit'),
            handler: 'onEdit',
            disabled: true,
        },
        {
            xtype: 'proxmoxStdRemoveButton',
            baseurl: '/api2/json/config/samba',
            callback: function() {
                this.up('grid').getStore().reload();
            },
        },
    ],

    columns: [
        {
            header: gettext('Name'),
            dataIndex: 'name',
            flex: 1,
            renderer: Ext.String.htmlEncode,
        },
        {
            header: gettext('Path'),
            dataIndex: 'path',
            flex: 2,
            renderer: Ext.String.htmlEncode,
        },
        {
            header: gettext('Comment'),
            dataIndex: 'comment',
            flex: 2,
            renderer: Ext.String.htmlEncode,
        },
    ],

    listeners: {
        itemdblclick: 'onEdit',
    },
});
