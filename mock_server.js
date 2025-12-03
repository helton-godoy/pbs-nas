const express = require('express');
const bodyParser = require('body-parser');
const app = express();
const port = 3000;

app.use(bodyParser.json());
app.use(bodyParser.urlencoded({ extended: true }));

// Serve static files from 'www'
app.use(express.static('www'));

// --- Mock API Data ---
let shares = [
    { name: 'backup_share', path: '/mnt/datastore/backup', comment: 'General Backup', zfs_snapshots: true },
    { name: 'timemachine', path: '/mnt/datastore/tm', comment: 'Mac TimeMachine', timemachine: true, advanced_acl: true },
    { name: 'readonly_docs', path: '/mnt/datastore/docs', comment: 'Documentation Archive', read_only: true },
    { name: 'zfs_dataset', path: '/mnt/pool/dataset', comment: 'ZFS Features Enabled', zfs_snapshots: true, advanced_acl: true }
];

// --- API Routes ---

// List Shares
app.get('/api2/json/config/samba', (req, res) => {
    console.log('[MOCK API] GET /api2/json/config/samba - Listing shares');
    // ExtJS stores usually expect 'data' property
    res.json({ data: shares });
});

// Create/Update Share (Generic Handler for POST/PUT)
// Note: ExtJS might send POST for create and PUT for update.
app.post('/api2/json/config/samba', (req, res) => {
    console.log('[MOCK API] POST /api2/json/config/samba - Creating share:', req.body);
    shares.push(req.body);
    res.json({ success: true });
});

app.put('/api2/json/config/samba/:name', (req, res) => {
    console.log(`[MOCK API] PUT /api2/json/config/samba/${req.params.name} - Updating share:`, req.body);
    // In a real mock we would update 'shares' array, but logging is sufficient for proto
    res.json({ success: true });
});

// Delete Share
app.delete('/api2/json/config/samba/:name', (req, res) => {
    console.log(`[MOCK API] DELETE /api2/json/config/samba/${req.params.name}`);
    shares = shares.filter(s => s.name !== req.params.name);
    res.json({ success: true });
});

// Join Domain
app.post('/api2/json/config/samba/join', (req, res) => {
    const { realm, username } = req.body;
    console.log(`[MOCK AD] Joining Realm: ${realm} with User: ${username}... (Simulating 2s delay)`);

    setTimeout(() => {
        console.log('[MOCK AD] Join Successful');
        res.json({ success: true });
    }, 2000);
});

// Global Config (Missing in real implementation but useful for frontend view)
// Currently the view is static placeholder, but if it fetched data:
app.get('/api2/json/config/samba/global', (req, res) => {
    res.json({ data: { workgroup: 'WORKGROUP', security: 'User' } });
});


app.listen(port, () => {
    console.log(`🚀 Proxmox Web Simulator running at http://localhost:${port}`);
    console.log(`📂 Serving static files from ./www`);
});
