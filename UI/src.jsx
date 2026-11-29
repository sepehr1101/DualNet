import React, { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import {
  Alert, Box, Button, Chip, CssBaseline, MenuItem, Paper, Stack, TextField,
  ThemeProvider, Typography, createTheme
} from '@mui/material';

const theme = createTheme({
  palette: {
    mode: 'dark',
    background: { default: '#110e1a', paper: '#1c1729' },
    primary: { main: '#bc9afa' }
  },
  shape: { borderRadius: 14 },
  typography: { fontFamily: 'Segoe UI, system-ui, sans-serif', button: { textTransform: 'none' } }
});

function AdapterCard({ title, kind, adapters, value, onChange }) {
  const selected = adapters.find(adapter => adapter.id === value);
  return (
    <Paper variant="outlined" sx={{ p: 2.5, flex: 1, minWidth: 0 }}>
      <Stack spacing={2}>
        <Typography variant="h6">{title}</Typography>
        <TextField select label="Adapter" size="small" fullWidth value={value}
          onChange={event => onChange(event.target.value)}>
          <MenuItem value="">Select adapter</MenuItem>
          {adapters.filter(adapter => adapter.kind === kind).map(adapter => (
            <MenuItem key={adapter.id} value={adapter.id}>{adapter.name}</MenuItem>
          ))}
        </TextField>
        {selected && <Chip size="small" sx={{ alignSelf: 'start' }}
          label={selected.connected ? 'Connected' : 'Disconnected'}
          color={selected.connected ? 'success' : 'default'} />}
        {selected && <Typography color="text.secondary" variant="body2">
          {selected.addresses.join(', ') || 'No IPv4 address'}
        </Typography>}
      </Stack>
    </Paper>
  );
}

function App() {
  const [adapters, setAdapters] = useState([]);
  const [profile, setProfile] = useState({ lanId: '', wifiId: '', gateway: '', prefixes: '', dns: '' });
  const [routes, setRoutes] = useState([]);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  async function refresh() {
    setBusy(true);
    setRoutes([]);
    setError('');
    try {
      const response = await fetch('/api/adapters');
      if (!response.ok) throw new Error('Unable to read Windows network adapters.');
      setAdapters(await response.json());
    } catch (problem) {
      setError(problem.message);
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => { refresh(); }, []);

  function update(key, value) {
    setRoutes([]);
    setError('');
    setProfile(current => ({ ...current, [key]: value }));
  }

  async function preview(event) {
    event.preventDefault();
    setBusy(true);
    setError('');
    setRoutes([]);
    const split = value => value.split(/[\s,]+/).filter(Boolean);
    try {
      const response = await fetch('/api/preview', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          lanId: profile.lanId, wifiId: profile.wifiId, gateway: profile.gateway.trim(),
          internalPrefixes: split(profile.prefixes), dnsServers: split(profile.dns)
        })
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? 'Preview failed.');
      setRoutes(result);
    } catch (problem) {
      setError(problem.message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Box component="main" sx={{ maxWidth: 670, mx: 'auto', px: 3, py: 5 }}>
      <Stack component="form" onSubmit={preview} spacing={3}>
        <Stack direction="row" spacing={1.5} alignItems="center">
          <Box aria-hidden="true" sx={{ bgcolor: '#563483', borderRadius: 1, px: 1.4, py: .6 }}>
            <Typography fontSize={24}>⑂</Typography>
          </Box>
          <Typography component="h1" variant="h4" fontWeight={700}>DualNet</Typography>
          <Box sx={{ flex: 1 }} />
          <Button onClick={refresh} disabled={busy}>Refresh</Button>
        </Stack>

        <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2}>
          <AdapterCard title="Office LAN" kind="lan" adapters={adapters}
            value={profile.lanId} onChange={value => update('lanId', value)} />
          <AdapterCard title="Wi-Fi / Hotspot" kind="wifi" adapters={adapters}
            value={profile.wifiId} onChange={value => update('wifiId', value)} />
        </Stack>

        <Stack spacing={2}>
          <TextField label="LAN gateway" placeholder="10.20.0.1" size="small" required
            value={profile.gateway} onChange={event => update('gateway', event.target.value)} />
          <TextField label="Internal IPv4 prefixes" placeholder="10.30.0.0/16, 10.40.1.8/32" size="small"
            value={profile.prefixes} onChange={event => update('prefixes', event.target.value)} />
          <TextField label="Internal DNS IPv4 addresses" placeholder="10.30.0.53" size="small"
            value={profile.dns} onChange={event => update('dns', event.target.value)} />
        </Stack>
        {error && <Alert severity="error">{error}</Alert>}

        <Stack direction="row" justifyContent="space-between" alignItems="center" spacing={1}>
          <Typography color="text.secondary" variant="body2">Read-only preview</Typography>
          <Button variant="contained" type="submit" disabled={busy || !profile.lanId || !profile.wifiId}>
            Preview routes
          </Button>
        </Stack>

        {routes.length > 0 && (
          <Paper variant="outlined" aria-live="polite" sx={{ p: 2.5 }}>
            <Typography variant="h6" gutterBottom>Proposed IPv4 routes</Typography>
            {routes.map(route => (
              <Box key={route.destination} sx={{ py: 0.75 }}>
                <Typography fontWeight={600}>{route.destination} · {route.adapter}</Typography>
                <Typography variant="body2" color="text.secondary">{route.purpose} · {route.nextHop}</Typography>
              </Box>
            ))}
          </Paper>
        )}
      </Stack>
    </Box>
  );
}

createRoot(document.getElementById('root')).render(
  <ThemeProvider theme={theme}><CssBaseline /><App /></ThemeProvider>
);
