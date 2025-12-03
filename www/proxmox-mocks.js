// Proxmox Web Simulator - Framework Mock
// This file mimics the basic behavior of ExtJS and Proxmox widget toolkit
// sufficient to render the defined views in a browser.

// --- 1. Basic ExtJS Stub ---
window.Ext = {
    define: function(className, config) {
        console.log(`[Ext.define] Defined class: ${className}`);
        window[className] = config; // Expose config globally for "create" to find it (simplification)

        // Handle alias/widget registration
        if (config.alias) {
            const alias = config.alias.replace('widget.', '');
            window.Ext._widgets = window.Ext._widgets || {};
            window.Ext._widgets[alias] = className;
        }

        // Handle Controller
        if (config.controller && config.controller.xclass === 'Ext.app.ViewController') {
             // Attach methods to the prototype or similar mechanism in a real app
        }
    },
    create: function(className, config) {
        console.log(`[Ext.create] Instantiating ${className}`, config);

        // Resolve alias if passed name is not a class name
        if (!window[className] && window.Ext._widgets && window.Ext._widgets[className]) {
            className = window.Ext._widgets[className];
        }

        let classDef = window[className];
        if (!classDef) {
            // Check if it is a standard Ext class mock
            if (className === 'PBS.config.SambaEditWindow') return new MockEditWindow(config);
            if (className === 'PBS.config.AdJoinWindow') return new MockEditWindow(config); // Reuse EditWindow mock
            // Fallback for generic widgets
            return new MockWidget(className, config);
        }

        // If it's one of our defined views (SambaView, etc), we instantiate a MockContainer
        // that creates DOM elements based on 'items'.
        return new MockContainer(classDef, config);
    },
    data: { Model: class {} },
    app: { ViewController: class {} },
    String: { htmlEncode: (s) => s }
};

// --- 2. Global Utilities ---
window.gettext = function(s) { return s; };
window.Proxmox = {
    window: { Edit: 'Proxmox.window.Edit' },
    panel: { InputPanel: 'Proxmox.panel.InputPanel' },
    Utils: {
        API2Request: function(options) {
            console.log('[Proxmox.Utils.API2Request]', options);
            // Simple fetch wrapper
            fetch(options.url, {
                method: options.method,
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(options.params)
            })
            .then(r => r.json())
            .then(data => {
                if(options.success) options.success({ result: { data: data }});
            })
            .catch(e => {
                if(options.failure) options.failure(e);
            });
        }
    },
    Mixin: { CBind: 'Mixin.CBind' }
};

// --- 3. UI Rendering Mocks (The Magic) ---

class MockWidget {
    constructor(xtype, config) {
        this.xtype = xtype;
        this.config = config || {};
        this.el = document.createElement('div');
        this.el.className = `mock-widget mock-${xtype}`;
        this.render();
    }

    render() {
        // Basic Rendering logic based on type
        if (this.config.text) {
            this.el.innerText = this.config.text;
            if (this.config.handler) {
                this.el.onclick = this.config.handler.bind(this); // Bind scope?
                this.el.style.cursor = 'pointer';
                this.el.classList.add('btn');
            }
        }
    }

    show() { document.body.appendChild(this.el); }
    up(selector) { return { getStore: () => ({ reload: () => console.log('Reload called') }) }; } // Mock up() traversal
}

class MockContainer {
    constructor(definition, instanceConfig) {
        this.def = definition;
        this.config = instanceConfig || {};
        this.el = document.createElement('div');
        this.el.className = 'mock-container';

        // Merge config
        this.title = this.config.title || this.def.title;

        this.render();
    }

    render() {
        // Title Bar
        if (this.title) {
            const h3 = document.createElement('h3');
            h3.innerText = this.title;
            this.el.appendChild(h3);
        }

        // Toolbar (tbar)
        if (this.def.tbar) {
            const tbar = document.createElement('div');
            tbar.className = 'mock-tbar';
            this.def.tbar.forEach(item => {
                if (item === '-') return; // Separator
                const btn = document.createElement('button');
                btn.innerText = item.text || item.xtype;
                btn.onclick = () => {
                    // Quick hack to resolve handler name string to function in controller
                    if (typeof item.handler === 'string' && this.def.controller) {
                        this.def.controller[item.handler].call({ getView: () => this });
                    } else if (typeof item.handler === 'function') {
                        item.handler.call(this); // Context might be wrong but sufficient for mock
                    }
                };
                tbar.appendChild(btn);
            });
            this.el.appendChild(tbar);
        }

        // Items (Recursively render)
        if (this.def.items) {
            const content = document.createElement('div');
            content.className = 'mock-content';

            this.def.items.forEach(itemDef => {
                if (itemDef.xtype === 'gridpanel') {
                    content.appendChild(this.renderGrid(itemDef));
                } else if (itemDef.xtype === 'pbsSambaGlobalView') {
                    // It's a custom widget, we should instantiate it via Ext.create ideally
                    // For prototype, we cheat:
                    const globalView = new MockContainer(window['PBS.config.SambaGlobalView']);
                    content.appendChild(globalView.el);
                } else if (itemDef.xtype === 'inputpanel') {
                     // Render input fields
                     content.appendChild(this.renderInputPanel(itemDef));
                } else if (itemDef.xtype === 'displayfield' || itemDef.xtype === 'textfield') {
                    // Render field directly
                    const field = document.createElement('div');
                    field.innerHTML = `<strong>${itemDef.fieldLabel}:</strong> ${itemDef.value || itemDef.emptyText || ''}`;
                    content.appendChild(field);
                }
            });
            this.el.appendChild(content);
        }
    }

    renderGrid(gridDef) {
        const gridEl = document.createElement('div');
        gridEl.className = 'mock-grid';
        gridEl.innerHTML = '<h4>Grid: ' + (gridDef.title || '') + '</h4>';

        // Mock Load Data
        fetch('/api2/json/config/samba')
            .then(r => r.json())
            .then(data => {
                const table = document.createElement('table');
                table.border = "1";

                // Header
                const thead = document.createElement('tr');
                gridDef.columns.forEach(col => {
                    const th = document.createElement('th');
                    th.innerText = col.header;
                    thead.appendChild(th);
                });
                table.appendChild(thead);

                // Body
                data.data.forEach(row => {
                    const tr = document.createElement('tr');
                    gridDef.columns.forEach(col => {
                        const td = document.createElement('td');
                        td.innerText = row[col.dataIndex] || '';
                        tr.appendChild(td);
                    });
                    table.appendChild(tr);
                });

                gridEl.appendChild(table);
            });

        return gridEl;
    }

    renderInputPanel(panelDef) {
        const div = document.createElement('div');
        if(panelDef.items) {
            panelDef.items.forEach(field => {
                const f = document.createElement('div');
                f.style.margin = "5px";
                f.innerHTML = `<label>${field.fieldLabel}</label> <input type="${field.inputType || 'text'}" name="${field.name}" value="${field.value || ''}" placeholder="${field.emptyText||''}"/>`;
                div.appendChild(f);
            });
        }
        return div;
    }

    // ExtJS methods mocked
    show() { document.body.appendChild(this.el); }
    getStore() { return { reload: () => window.location.reload() }; } // Lazy reload
    getView() { return this; }
    getSelection() { return [{ data: { name: 'mock_selection' } }]; } // Always select something for Edit test
}

// Special Mock for Window
class MockEditWindow extends MockContainer {
    constructor(config) {
        // Find the class definition based on className if possible, or use a generic EditWindow def
        // We cheat and inspect the config to guess which Window class it is or just render generic inputs
        // In the controller we did: Ext.create('PBS.config.AdJoinWindow', ...)
        // But Ext.create implementation above returns new MockEditWindow(config) directly for windows.
        // We need the definition to render items!

        // Let's assume we can find the definition by checking registered classes
        let def = window['PBS.config.AdJoinWindow'];
        if (config.url && config.url.includes('join')) {
             def = window['PBS.config.AdJoinWindow'];
        } else {
             def = window['PBS.config.SambaEditWindow'];
        }

        super(def, config);
        this.el.classList.add('mock-window');
        this.el.style.border = "2px solid red";
        this.el.style.position = "absolute";
        this.el.style.top = "50px";
        this.el.style.left = "50px";
        this.el.style.zIndex = 1000;
        this.el.style.background = "white";
        this.el.style.padding = "20px";

        // Add Submit Button
        const submitBtn = document.createElement('button');
        submitBtn.innerText = this.def.submitText || "Submit";
        submitBtn.onclick = () => {
            console.log(`[MockEditWindow] Submitting to ${this.def.url}`);

            // Gather values
            const inputs = this.el.querySelectorAll('input');
            const payload = {};
            inputs.forEach(i => payload[i.name] = i.value);

            // API Call
            fetch(this.def.url || config.url, {
                method: this.def.method || config.method,
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload)
            }).then(r => r.json()).then(d => {
                console.log('Result:', d);
                this.close();
                if(config.listeners && config.listeners.destroy) config.listeners.destroy();
            });
        };
        this.el.appendChild(document.createElement('br'));
        this.el.appendChild(submitBtn);

        const closeBtn = document.createElement('button');
        closeBtn.innerText = "Cancel";
        closeBtn.onclick = () => this.close();
        this.el.appendChild(closeBtn);
    }

    close() {
        this.el.remove();
    }
}
