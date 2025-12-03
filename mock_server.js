const express = require('express');
const bodyParser = require('body-parser');
const cors = require('cors');
const app = express();
const port = 3000;

app.use(cors());
app.use(bodyParser.json());
app.use(bodyParser.urlencoded({ extended: true }));

// Serve static files from 'www'
app.use(express.static('www'));

// --- Mock API Data ---
let shares = [
    {
        name: 'Public',
        path: '/mnt/tank/public',
        comment: 'General Public Share',
        zfs_snapshots: false,
        guest_ok: true,
        acl_mode: 'posix'
    },
    {
        name: 'Backups',
        path: '/mnt/tank/tm',
        comment: 'Mac TimeMachine',
        time_machine: true,
        zfs_snapshots: true,
        acl_mode: 'restricted'
    },
    {
        name: 'SecureDocs',
        path: '/mnt/tank/sec',
        comment: 'Confidential',
        read_only: false,
        zfs_snapshots: true,
        acl_mode: 'windows_advanced',
        guest_ok: false
    },
    {
        name: 'ReadOnlyArchive',
        path: '/mnt/tank/archive',
        comment: 'Legacy Data',
        read_only: true,
        zfs_snapshots: true,
        acl_mode: 'posix'
    }
];

let datastores = [
    { store: "tank", path: "/mnt/tank", comment: "Main ZFS Pool" },
    { store: "ssd-fast", path: "/mnt/ssd", comment: "Cache Pool" }
];

// --- API Routes ---

// List Shares
app.get('/api2/json/config/samba', (req, res) => {
    console.log('[MOCK API] GET /api2/json/config/samba - Listing shares');
    res.json({ data: shares });
});

// Create Share
app.post('/api2/json/config/samba', (req, res) => {
    console.log('[MOCK API] POST /api2/json/config/samba - Creating share:', req.body);
    const newShare = { ...req.body, zfs_snapshots: true, acl_mode: 'posix' }; // Defaults
    shares.push(newShare);
    res.json({ success: true, data: newShare });
});

// Update Share
app.put('/api2/json/config/samba/:name', (req, res) => {
    console.log(`[MOCK API] PUT /api2/json/config/samba/${req.params.name} - Updating:`, req.body);
    const index = shares.findIndex(s => s.name === req.params.name);
    if (index !== -1) {
        shares[index] = { ...shares[index], ...req.body };
    }
    res.json({ success: true });
});

// Delete Share
app.delete('/api2/json/config/samba/:name', (req, res) => {
    console.log(`[MOCK API] DELETE /api2/json/config/samba/${req.params.name}`);
    shares = shares.filter(s => s.name !== req.params.name);
    res.json({ success: true });
});

// Get Share Detail
app.get('/api2/json/config/samba/:name', (req, res) => {
    const share = shares.find(s => s.name === req.params.name);
    if (share) res.json({ data: share });
    else res.status(404).json({ success: false, message: "Not found" });
});

// Join Domain
app.post('/api2/json/config/samba/join', (req, res) => {
    const { realm, username } = req.body;
    console.log(`[AD JOIN] Domain: ${realm}, User: ${username} (Simulating 2.5s delay)`);

    setTimeout(() => {
        console.log('[AD JOIN] Success');
        res.json({ success: true });
    }, 2500);
});

// Datastores (Admin)
app.get('/api2/json/admin/datastore', (req, res) => {
    console.log('[MOCK API] GET /api2/json/admin/datastore');
    res.json({ data: datastores });
});

// Global Config
app.get('/api2/json/config/samba/global', (req, res) => {
    // If the frontend tries to fetch global config (future proofing)
    res.json({ data: { workgroup: 'WORKGROUP', security: 'User' } });
});

// Bind to 0.0.0.0 for external access (Project IDX requirement)
app.listen(port, '0.0.0.0', () => {
    console.log(`🚀 Proxmox Web Simulator running at http://0.0.0.0:${port}`);
    console.log(`📂 Serving static files from ./www`);
});
