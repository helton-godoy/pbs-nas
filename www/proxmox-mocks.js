// Proxmox Web Simulator - Framework Mock v2
// Mimics ExtJS/Proxmox Widget Toolkit for Project IDX Visualization

// --- 1. Basic ExtJS Stub ---
window.Ext = {
    _widgets: {},
    define: function(className, config) {
        console.log(`[Ext.define] ${className}`);
        window[className] = config;

        if (config.alias) {
            const aliases = Array.isArray(config.alias) ? config.alias : [config.alias];
            aliases.forEach(a => {
                const alias = a.replace('widget.', '');
                window.Ext._widgets[alias] = className;
            });
        }
    },
    create: function(className, config) {
        // Resolve alias
        if (!window[className] && window.Ext._widgets[className]) {
            className = window.Ext._widgets[className];
        }

        let classDef = window[className];

        // Handle undefined classes gracefully (fallback widget)
        if (!classDef) {
            console.warn(`[Ext.create] Class not found: ${className}. Using generic mock.`);
            return new MockWidget(className, config);
        }

        // Special handling for our Views vs Standard Widgets
        // If it looks like a View (has items/tbar or custom class), use MockContainer
        // If it looks like a basic widget (textfield), use MockWidget logic (or MockContainer handles it too)
        return new MockContainer(classDef, config);
    },
    data: { Model: class {} },
    app: { ViewController: class {} },
    String: { htmlEncode: (s) => s ? String(s).replace(/</g, "&lt;").replace(/>/g, "&gt;") : '' },
    tab: { Panel: 'Ext.tab.Panel' }
};

// --- 2. Global Utilities ---
window.gettext = function(s) { return s; };
window.Proxmox = {
    window: { Edit: 'Proxmox.window.Edit' },
    panel: { InputPanel: 'Proxmox.panel.InputPanel' },
    Utils: {
        API2Request: function(options) {
            console.log('[API Request]', options.method, options.url);

            // Show loading mask on target if provided
            if (options.waitMsgTarget) {
                options.waitMsgTarget.mask("Loading...");
            }

            fetch(options.url, {
                method: options.method,
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(options.params)
            })
            .then(r => r.json())
            .then(data => {
                if (options.waitMsgTarget) options.waitMsgTarget.unmask();
                if(options.success) options.success({ result: { data: data }});
            })
            .catch(e => {
                if (options.waitMsgTarget) options.waitMsgTarget.unmask();
                console.error("API Error", e);
                if(options.failure) options.failure(e);
            });
        }
    },
    Mixin: { CBind: 'Mixin.CBind' }
};

// --- 3. UI Rendering Mocks ---

class MockWidget {
    constructor(xtype, config) {
        this.xtype = xtype;
        this.config = config || {};
        this.el = document.createElement('div');
        this.el.className = `mock-widget mock-${xtype}`;
        this.render();
    }

    render() {
        // Generic renderer
        this.el.innerText = `[${this.xtype}] ${this.config.text || ''}`;
    }

    show() { document.body.appendChild(this.el); }
    mask(msg) { this.el.classList.add('masked'); this.el.dataset.mask = msg; }
    unmask() { this.el.classList.remove('masked'); }
}

class MockContainer {
    constructor(definition, instanceConfig) {
        this.def = definition || {};
        this.config = instanceConfig || {};
        this.el = document.createElement('div');
        this.el.className = 'mock-container';

        // Merge config
        this.title = this.config.title || this.def.title;

        // Apply mixins/properties
        if (this.def.extend === 'Ext.tab.Panel') {
            this.el.classList.add('mock-tab-panel');
        } else if (this.def.extend === 'Proxmox.window.Edit') {
            this.el.classList.add('mock-window');
            this.isWindow = true;
        }

        this.render();
    }

    render() {
        // Header
        if (this.title) {
            const header = document.createElement('div');
            header.className = 'mock-header';
            header.innerHTML = `<h3>${this.title}</h3>`;
            if (this.isWindow) {
                const close = document.createElement('span');
                close.className = 'mock-close';
                close.innerHTML = '&times;';
                close.onclick = () => this.close();
                header.appendChild(close);
            }
            this.el.appendChild(header);
        }

        // Toolbar
        if (this.def.tbar) {
            const tbar = document.createElement('div');
            tbar.className = 'mock-tbar';
            this.def.tbar.forEach(item => {
                if (item === '-') return;
                const btn = document.createElement('button');
                btn.className = 'mock-btn';
                btn.innerHTML = `<i class="fa fa-cog"></i> ${item.text || item.xtype}`;
                btn.onclick = () => {
                    // Handler resolution
                    if (typeof item.handler === 'string' && this.def.controller) {
                        // Bind simple controller mock
                        const ctrl = { getView: () => this };
                        this.def.controller[item.handler].call(ctrl);
                    } else if (typeof item.handler === 'function') {
                        item.handler.call(this);
                    }
                };
                tbar.appendChild(btn);
            });
            this.el.appendChild(tbar);
        }

        // Items (Recursive)
        const items = this.config.items || this.def.items;
        if (items) {
            const body = document.createElement('div');
            body.className = 'mock-body';

            // Tab Panel Logic
            if (this.def.extend === 'Ext.tab.Panel') {
                this.renderTabs(items, body);
            } else {
                this.renderItems(items, body);
            }

            this.el.appendChild(body);
        }

        // Window Buttons
        if (this.isWindow) {
            const footer = document.createElement('div');
            footer.className = 'mock-footer';

            const submitBtn = document.createElement('button');
            submitBtn.className = 'mock-btn primary';
            submitBtn.innerText = this.def.submitText || "Submit";
            submitBtn.onclick = () => this.doSubmit();

            footer.appendChild(submitBtn);
            this.el.appendChild(footer);
        }
    }

    renderTabs(items, container) {
        const tabBar = document.createElement('div');
        tabBar.className = 'mock-tab-bar';
        const tabContent = document.createElement('div');
        tabContent.className = 'mock-tab-content';

        items.forEach((item, index) => {
            const tabBtn = document.createElement('div');
            tabBtn.className = `mock-tab ${index === 0 ? 'active' : ''}`;
            tabBtn.innerText = item.title || 'Tab';

            const tabPane = document.createElement('div');
            tabPane.className = `mock-tab-pane ${index === 0 ? 'active' : ''}`;

            // Render item content into tabPane
            // If item has xtype, we might need to "create" it to render fully
            if (item.xtype) {
                // If it's a known view/widget
                if (window.Ext._widgets[item.xtype] || item.xtype.startsWith('pbs')) {
                    // Try to instantiate it
                    const widget = window.Ext.create(item.xtype, item);
                    tabPane.appendChild(widget.el);
                } else if (item.xtype === 'gridpanel') {
                    tabPane.appendChild(this.renderGrid(item));
                } else {
                    tabPane.innerText = `[${item.xtype}] Content`;
                }
            } else {
                tabPane.innerText = "Tab Content";
            }

            tabBtn.onclick = () => {
                // Switch tabs
                tabBar.querySelectorAll('.mock-tab').forEach(t => t.classList.remove('active'));
                tabContent.querySelectorAll('.mock-tab-pane').forEach(p => p.classList.remove('active'));
                tabBtn.classList.add('active');
                tabPane.classList.add('active');
            };

            tabBar.appendChild(tabBtn);
            tabContent.appendChild(tabPane);
        });

        container.appendChild(tabBar);
        container.appendChild(tabContent);
    }

    renderItems(items, container) {
        items.forEach(item => {
            if (item.xtype === 'gridpanel') {
                container.appendChild(this.renderGrid(item));
            } else if (item.xtype === 'inputpanel') {
                container.appendChild(this.renderInputPanel(item));
            } else if (item.xtype === 'displayfield' || item.xtype === 'textfield' || item.xtype === 'pmxDisplayEditField') {
                container.appendChild(this.renderField(item));
            } else if (item.xtype && (window.Ext._widgets[item.xtype] || item.xtype.startsWith('pbs'))) {
                 const widget = window.Ext.create(item.xtype, item);
                 container.appendChild(widget.el);
            } else {
                // container.appendChild(new MockWidget(item.xtype || 'panel', item).el);
            }
        });
    }

    renderGrid(gridDef) {
        const gridEl = document.createElement('div');
        gridEl.className = 'mock-grid';

        const table = document.createElement('table');
        const thead = document.createElement('thead');
        const tr = document.createElement('tr');
        gridDef.columns.forEach(col => {
            const th = document.createElement('th');
            th.innerText = col.header;
            tr.appendChild(th);
        });
        thead.appendChild(tr);
        table.appendChild(thead);

        const tbody = document.createElement('tbody');
        table.appendChild(tbody);
        gridEl.appendChild(table);

        // Fetch Data
        fetch('/api2/json/config/samba')
            .then(r => r.json())
            .then(res => {
                const data = res.data || [];
                data.forEach(rec => {
                    const row = document.createElement('tr');
                    gridDef.columns.forEach(col => {
                        const cell = document.createElement('td');
                        let val = rec[col.dataIndex];
                        if (col.renderer) val = col.renderer(val, {}, rec); // Simple renderer mock
                        cell.innerHTML = val || '';
                        row.appendChild(cell);
                    });

                    // Row click simulation
                    row.onclick = () => {
                        tbody.querySelectorAll('tr').forEach(r => r.classList.remove('selected'));
                        row.classList.add('selected');
                        this.selectedRecord = rec;
                    };

                    tbody.appendChild(row);
                });
            });

        return gridEl;
    }

    renderInputPanel(panelDef) {
        const div = document.createElement('div');
        div.className = 'mock-input-panel';
        if (panelDef.items) {
            panelDef.items.forEach(item => {
                div.appendChild(this.renderField(item));
            });
        }
        return div;
    }

    renderField(fieldDef) {
        const wrap = document.createElement('div');
        wrap.className = 'mock-field-wrap';

        const label = document.createElement('label');
        label.innerText = fieldDef.fieldLabel || '';
        wrap.appendChild(label);

        let input;
        if (fieldDef.xtype === 'displayfield') {
            input = document.createElement('span');
            input.className = 'mock-display-field';
            let val = fieldDef.value;
            if(fieldDef.renderer) val = fieldDef.renderer(val);
            input.innerText = val || '';
        } else {
            input = document.createElement('input');
            input.type = fieldDef.inputType || 'text';
            input.name = fieldDef.name;
            input.placeholder = fieldDef.emptyText || '';
            input.value = fieldDef.value || '';
            if (fieldDef.allowBlank === false) input.required = true;
        }
        wrap.appendChild(input);
        return wrap;
    }

    doSubmit() {
        console.log('[MockContainer] doSubmit');
        const url = this.config.url || this.def.url;
        const method = this.config.method || this.def.method || 'POST';

        const payload = {};
        this.el.querySelectorAll('input').forEach(i => {
            if(i.name) payload[i.name] = i.value;
        });

        // Use Proxmox Utils
        window.Proxmox.Utils.API2Request({
            url: url,
            method: method,
            params: payload,
            waitMsgTarget: this,
            success: () => {
                console.log('Success!');
                this.close();
                // Trigger reload on listeners if defined
                if (this.config.listeners && this.config.listeners.destroy) {
                    this.config.listeners.destroy();
                }
            },
            failure: (e) => alert("Failed: " + e)
        });
    }

    // API
    show() {
        document.body.appendChild(this.el);
        // Center window
        if (this.isWindow) {
            const rect = this.el.getBoundingClientRect();
            this.el.style.left = (window.innerWidth - rect.width) / 2 + 'px';
            this.el.style.top = '100px';
        }
    }

    close() { this.el.remove(); }
    mask(msg) {
        const m = document.createElement('div');
        m.className = 'mock-mask';
        m.innerText = msg;
        this.el.appendChild(m);
    }
    unmask() {
        const m = this.el.querySelector('.mock-mask');
        if(m) m.remove();
    }

    getStore() {
        return {
            reload: () => {
                // If it's a grid, we should re-fetch.
                // For this mock, we just re-render everything or reload page
                console.log('Store Reload Requested');
                // Cheap hack: find the grid element and re-render grid items?
                // Or just reload page as previously done
                window.location.reload();
            }
        };
    }
    getView() { return this; }
    getSelection() {
        // Find grid inside? Or if this IS the grid
        // Our mock architecture nests the grid inside tabs.
        // This method is called by controller scope.
        // We need to return the selected record from the grid.
        // We'll traverse down to find the grid container logic.
        // Or store selection globally for mock.
        return this.selectedRecord ? [{data: this.selectedRecord}] : [];
    }
}
