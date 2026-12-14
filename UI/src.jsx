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
  const [profile, setProfile] = useState({ lanId: '', wifiId: '', gateway: '', prefixes: '', dns: '', internetDns: '', domain: 'abfaisfahan.com' });
  const [routes, setRoutes] = useState([]);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const lan = adapters.find(adapter => adapter.id === profile.lanId);
  const gateways = lan?.gateways ?? [];
  const automaticGateway = gateways.length === 1 ? gateways[0] : '';

  async function refresh() {
    setBusy(true);
    setRoutes([]);
    setError('');
    try {
      const response = await fetch('/api/adapters');
      if (!response.ok) throw new Error('Unable to read Windows network adapters.');
      const snapshot = await response.json();
      setAdapters(snapshot);
      setProfile(current => ({ ...current, gateway: '' }));
    } catch (problem) {
      setError(problem.message);
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => { refresh(); }, []);

  function update(key, value) { setMessage("");setCheck(null);
    setRoutes([]);
    setError('');
    setProfile(current => ({
      ...current, [key]: value, ...(key==="wifiId" && {internetDns:adapters.find(a=>a.id===value)?.dns?.find(d=>/^\d+\.\d+\.\d+\.\d+$/.test(d))||""}), ...(key === 'lanId' && { gateway: '' })
    }));
  }

  const [message,setMessage]=useState('');
  const [check,setCheck]=useState(null);
  async function testGoogle(){
    setBusy(true);setCheck(null);
    try{
      const response=await fetch('/api/check',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({wifiId:profile.wifiId})});
      if(!response.ok) throw Error('Check failed');
      setCheck(await response.json());
    }catch(e){setCheck({error:e.message,stage:'Local API'})}finally{setBusy(false)}
  }
  async function change(action){
    if(!window.confirm(action==='apply'?'اولویت وای‌فای، DNS اینترنت در صورت ورود، مسیرهای نمایش‌داده‌شده و DNS دامنه برای کل ویندوز ثبت شوند؟ تنظیمات پس از راه‌اندازی مجدد باقی می‌مانند.':'تنظیمات ثبت‌شده توسط DualNet حذف شوند؟')) return;
    setBusy(true);setError('');setMessage('');
    const split=v=>v.split(/[\s,]+/).filter(Boolean);
    try{
      const response=await fetch('/api/'+action,{method:'POST',headers:{'Content-Type':'application/json'},
        body:JSON.stringify({...profile,internalPrefixes:split(profile.prefixes),dnsServers:split(profile.dns)})});
      const result=await response.json();
      if(!response.ok) throw Error(result.error||'Operation failed');
      if(action==="apply") await testGoogle(); else setCheck(null);
      if(result.otherDefault){setRoutes([]);setError("مسیرهای داخلی ثبت شدند اما شبکهٔ دیگری مانند تونل VPN اولویت برابر یا بالاتر از وای‌فای دارد. مسیر اینترنت را بررسی کن.");return}
      setRoutes([]);setMessage(action==='apply'?'مسیرهای داخلی ثبت شدند و وای‌فای برای اینترنت IPv4 نسبت به LAN اولویت دارد.':'تنظیمات DualNet حذف شدند.');
    }catch(e){setError(e.message)}finally{setBusy(false)}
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
          internetDns:profile.internetDns, internalPrefixes: split(profile.prefixes), dnsServers: split(profile.dns)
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
      <Stack sx={{pointerEvents:busy?"none":"auto"}} component="form" onSubmit={preview} spacing={3}>
        <Stack direction="row" spacing={1.5} alignItems="center">
          <Box aria-hidden="true" sx={{ bgcolor: '#563483', borderRadius: 1, px: 1.4, py: .6 }}>
            <Typography fontSize={24}>⑂</Typography>
          </Box>
          <Typography component="h1" variant="h4" fontWeight={700}>DualNet 0.2.2</Typography>
          <Box sx={{ flex: 1 }} />
          <Button onClick={refresh} disabled={busy}>Refresh</Button>
        </Stack>

        <Paper component="details" variant="outlined" dir="rtl" lang="fa" sx={{p:2,lineHeight:2,fontSize:14}}>
          <summary style={{cursor:'pointer',color:'#d2b6ff'}}>راهنمای سریع | دسترسی به abfaisfahan.com از LAN</summary>
          <ol style={{paddingInlineStart:22}}>
            <li>کابل شبکه و وای‌فای را وصل کن. در Office LAN کارت شبکهٔ سازمان و در Wi-Fi کارت بی‌سیم را انتخاب کن. دروازهٔ LAN معمولاً خودکار پیدا می‌شود.</li>
            <li>دامنه را بدون https و ستاره بنویس. برای خود دامنه و همهٔ زیردامنه‌ها مثل <bdi>moshtarakin.abfaisfahan.com</bdi> همان <bdi>abfaisfahan.com</bdi> کافی است.</li>
            <li>در Internal IPv4 prefixes همهٔ بازه‌های سرورهای سازمان را با کاما جدا کن. برای یک سرور مثلاً <bdi>172.17.7.42/32</bdi> بنویس. پورت لازم نیست. در Internal DNS فقط IP سرور DNS سازمان را وارد کن. مقادیر واقعی را از مسئول شبکه بگیر.</li>
            <li>Preview routes را بزن، مسیرها را بررسی کن و با «اعمال در ویندوز» و تأیید مدیر ثبت کن. برای تغییر یا حذف، ابتدا «بازگردانی» را بزن.</li>
          </ol>
          برای اینترنت، وای‌فای نسبت به LAN اولویت می‌گیرد. تونل فعال ممکن است همچنان مسیر اصلی باشد. دامنه تعیین می‌کند ویندوز از کدام DNS بپرسد. فقط IPهای داخل بازه‌های ثبت‌شده از LAN هدایت می‌شوند، حتی اگر سایت دیگری هم از آن IP استفاده کند. IPv6، پروکسی و DNS اختصاصی مرورگر ممکن است مسیر دیگری داشته باشند.
        </Paper>
        <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2}>
          <AdapterCard title="Office LAN" kind="lan" adapters={adapters}
            value={profile.lanId} onChange={value => update('lanId', value)} />
          <AdapterCard title="Wi-Fi / Hotspot" kind="wifi" adapters={adapters}
            value={profile.wifiId} onChange={value => update('wifiId', value)} />
        </Stack>

        <Stack spacing={2}>
          {gateways.length > 1 ? (
            <TextField select label="LAN gateway" size="small" required
              helperText="Windows found multiple IPv4 gateways for this adapter."
              value={profile.gateway} onChange={event => update('gateway', event.target.value)}>
              <MenuItem value="" disabled>Select a gateway</MenuItem>
              {gateways.map(gateway => <MenuItem key={gateway} value={gateway}>{gateway}</MenuItem>)}
            </TextField>
          ) : (
            <TextField label="LAN gateway" size="small" disabled={!lan}
              required={Boolean(lan) && !automaticGateway}
              slotProps={{ input: { readOnly: Boolean(automaticGateway) } }}
              helperText={automaticGateway ? 'Detected from Windows' :
                lan ? 'No IPv4 gateway detected. Enter it manually.' : 'Select the Office LAN adapter.'}
              value={automaticGateway || profile.gateway}
              onChange={event => update('gateway', event.target.value)} />
          )}
          <TextField label="Internal domain" size="small" required value={profile.domain} onChange={e=>update('domain',e.target.value)}/>
          <TextField label="Internal IPv4 prefixes" placeholder="10.30.0.0/16, 10.40.1.8/32" size="small"
            value={profile.prefixes} onChange={event => update('prefixes', event.target.value)} />
          <TextField label="Internal DNS IPv4 addresses" placeholder="10.30.0.53" size="small"
            value={profile.dns} onChange={event => update('dns', event.target.value)} />
          <TextField label="Internet DNS (Wi-Fi IPv4)" size="small" value={profile.internetDns}
            helperText="برای دامنه‌های عمومی از این DNS استفاده می‌شود. برای حفظ DNS فعلی ویندوز، خالی بگذار. پس از تغییر هات‌اسپات بازگردانی و دوباره اعمال کن."
            onChange={e=>update('internetDns',e.target.value)}/>
          <Button variant="outlined" disabled={busy||!profile.wifiId} onClick={testGoogle}>تست اتصال به google.com</Button>
          {check && <Alert severity={check.ok?'success':'warning'} dir="rtl">
            {check.error ? <span>خطای اتصال در مرحلهٔ <bdi>{check.stage}</bdi> — <bdi>{check.error}</bdi></span> :
            <span>{check.wifi?'اتصال از وای‌فای انتخابی':'مسیر وای‌فای انتخابی تأیید نشد'} · <bdi>{check.adapter||'Unknown'} | HTTP {check.status}</bdi></span>}
            {check.local && <div dir="ltr">{check.local} → {check.remote}:443</div>}
          </Alert>}
        </Stack>
        {message && <Alert severity="success">{message}</Alert>}
        {error && <Alert severity="error">{error}</Alert>}

        <Stack direction="row" justifyContent="space-between" alignItems="center" spacing={1}>
          <Typography color="text.secondary" variant="body2">IPv4 · Wi-Fi + LAN</Typography>
          <Button variant="contained" type="submit" disabled={busy || !profile.lanId || !profile.wifiId}>
            Preview routes
          </Button>
        </Stack>

        <Stack direction="row" justifyContent="space-between">
          <Button disabled={busy} color="warning" onClick={()=>change('undo')}>بازگردانی</Button>
          <Button disabled={busy||!routes.length||!profile.dns.trim()||!profile.prefixes.trim()} variant="contained" onClick={()=>change('apply')}>اعمال در ویندوز</Button>
        </Stack>
        {routes.length > 0 && (
          <Paper variant="outlined" aria-live="polite" sx={{ p: 2.5 }}>
            <Typography variant="h6" gutterBottom>Wi-Fi + LAN IPv4 · {profile.domain}</Typography>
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


