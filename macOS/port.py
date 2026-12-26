"""Build a disposable, dependency-free Cargo workspace from the pinned OpenTick sources."""
from pathlib import Path
import re,sys
src=Path(__file__).resolve().parent.parent/'tools/opentick'
out=Path(sys.argv[1]).resolve()
out.mkdir(parents=True,exist_ok=True)
parts=[*sorted((src/'crates').iterdir()),src/'tests']
names=[p.name for p in parts]

def swap(s,a,b):
    assert s.count(a)==1,a
    return s.replace(a,b)

def native(s):
    s=s[:s.index('fn main() {')] + """
// Link to AppKit in the same process. Neither listener nor credentials are configurable.
#[no_mangle]
pub extern "C" fn opentick_start(high: u64, low: u64) -> u16 {
    let listener = match TcpListener::bind(("127.0.0.1",0)) {
        Ok(l) => l, Err(_) => return 0
    };
    let port = match listener.local_addr() { Ok(a) => a.port(), Err(_) => return 0 };
    let token = format!("{high:016x}{low:016x}");
    thread::spawn(move || serve(listener,token));
    port
}

fn serve(listener: TcpListener, token: String) {
""" + s[s.index('    let cfg = Arc::new(Config'):s.index('    let listener = match TcpListener::bind')] + s[s.index('    for conn in listener.incoming()'):]
    s=swap(s,'if cfg.token.len() == 0 && !host_allowed','if !host_allowed')
    return s.replace('.lock();','.lock().expect("paper engine mutex");')

def page():
    html=(src/'docs/index.html').read_text()
    html=swap(html,'<head>',"""<head>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; connect-src 'self'; base-uri 'none'; form-action 'none'">""")
    html=swap(html,"S.be = await OT.connect();","S.be = new OT.RemoteBackend('',window.paperKey); S.be.server = 'native';")
    html=swap(html,"'LIVE · NATIVE SERVER'","'PAPER · SIMULATED'")
    html=swap(html,"store.get('symbol', 1)","store.get('symbol', 3)")
    html=html.replace('#16c784','#38c8fa').replace('#ea3943','#ff984b')
    html=swap(html,"if (!store.get('makerSeen', false)) { $('maker').classList.add('open'); }","")
    # Resizing a canvas clears it. WebKit can defer the next animation frame while occluded.
    html=swap(html,'ctx.setTransform(DPR, 0, 0, DPR, 0, 0); draw();','ctx.setTransform(DPR, 0, 0, DPR, 0, 0); if (S.data) paint(); else draw();')
    html=swap(html,"S.be.subscribe((p) => {","S.be.subscribe((p) => { document.body.dataset.tick=String(p.t);")
    html=swap(html,"await Promise.all([loadCandles(), loadAccount(), loadAlerts(), loadReplay(), loadDom()]);","""await Promise.all([loadCandles(), loadAccount(), loadAlerts(), loadReplay(), loadDom()]);
if (S.data?.candles?.length && S.account && S.dom) { paint(); document.body.dataset.ready='yes'; }""")
    html=swap(html,"let x = 10; const y = 8;", "let x = 10, y = 8;")
    html=swap(html,"  put(`${ch >= 0 ?", """  if (x + 278 > plotW()) { x=10; y+=17; }
  put(`${ch >= 0 ?""")
    html=html.replace('>Margin required (10×)<','>Paper margin (10×)<')
    html=html.replace("buy ? 'Buy' : 'Sell'", "buy ? 'Paper buy' : 'Paper sell'")
    html=swap(html,'</head>',"<style>"+Path(__file__).with_name('desktop.css').read_text()+"</style></head>")
    return html

(out/'Cargo.toml').write_text('[workspace]\nresolver="2"\nmembers='+str(names)+'\n[profile.release]\noverflow-checks=true\n')
for part in parts:
    dest=out/part.name
    (dest/'src').mkdir(parents=True,exist_ok=True)
    deps=set()
    for file in (part/'src').glob('*.rt'):
        s=file.read_text()
        deps.update(re.findall(r'\bopentick_(\w+)::',s))
        s=re.sub(r'(?m)^#!\[(?:dialect|targets)\(.*?\)\]\n','',s)
        if part.name=='types':
            s=s.replace('#[derive(Drop, Clone)]','#[derive(Clone)]').replace('#[total]','')
            s=swap(s,'        ensures { 0 < result }','')
            s=swap(s,'    ensures { pos 0 ≤ℤ result }','')
            s+="""
#[test]
fn native_contract_cases() {
    use Timeframe::*;
    for t in [M1,M5,M15,M30,H1,H4,D1,W1] { assert!(t.interval_secs()>0); }
    for n in [i64::MIN,-1,0,1,i64::MAX] { assert_eq!(clamp_non_negative(n),n.max(0)); }
}
"""
        if part.name=='engine':
            s=swap(s,"pub enum EngineError","#[derive(Debug)]\npub enum EngineError")
        name=file.stem
        if name=='http':
            s=swap(s,'let mut end: usize = 0;', 'let end: usize;')
        if name=='main':
            s=native(s)
            name='lib'
            (dest/'src/assets').mkdir(exist_ok=True)
            (dest/'src/assets/terminal.html').write_text(page())
        (dest/'src'/(name+'.rs')).write_text(s)
    cfg=f'[package]\nname="opentick_{part.name}"\nversion="0.1.0"\nedition="2021"\n'
    if part.name=='server': cfg+='[lib]\ncrate-type=["staticlib"]\n'
    cfg+='[dependencies]\n'
    for dep in sorted(deps): cfg+=f'opentick_{dep}={{path="../{dep}"}}\n'
    (dest/'Cargo.toml').write_text(cfg)
