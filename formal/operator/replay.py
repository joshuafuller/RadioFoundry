# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare operator intent with rendered text, settings, storage and actual radio-core behavior."""
import json, re, shlex, subprocess, sys
from pathlib import Path

host = Path(sys.argv[2]).resolve()
profile = sys.argv[3]
out = Path(sys.argv[1]).resolve()
(out/"host").mkdir(parents=True, exist_ok=True)
exe = host/"out/proof/operator"
ref = {key:int(value) for key,value in (x.split("=") for x in (out/"oracle.txt").read_text().splitlines())}
rows = []
# Limit each comparison to the paths relevant to that PR.
def wanted(name):
    if profile in ("base", "main"):
        return True
    if profile in ("1844", "1867", "1867-base", "1867+1859"):
        return name.startswith(("W", "Q")) or name in {"D"+str(i) for i in range(5,13)}
    if profile == "1845":
        return name in {"S"+str(i) for i in range(1,9)}
    return name.startswith("E")

def call(name, args):
    p = subprocess.run([exe,*args], cwd=host, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, errors="replace", timeout=20)
    (out/"host"/(name+".log")).write_text(p.stdout)
    if p.returncode or "failures=0" not in p.stdout:
        raise RuntimeError(name + " fixture failure, inspect host transcript")
    return p.stdout

def record(name,args,expected,observed,note):
    row = dict(name=name, command=shlex.join(["out/proof/operator",*args]), expected=expected,
               observed=observed, outcome="MATCH" if expected==observed else "DIFF", note=note)
    rows.append(row)
    print(name, row["outcome"], observed if row["outcome"]=="DIFF" else "")

# Declare values independently of the C results. One simulated call per process.
for i,(fm,initial,target,own,reload) in enumerate([
        (0,180,30,0,0),(0,30,60,0,0),(0,180,0,0,0),(0,0,30,0,0),
        (1,180,30,0,0),(0,180,30,45,0),(0,180,30,0,1)],1):
    name = "S"+str(i)
    if not wanted(name):
        continue
    args = ["timeout",*map(str,[fm,initial,target,own,reload])]
    raw = call(name,args)
    obs = {k:int(v) for k,v in re.findall(r"(\w+)=(\d+)",raw)}
    time = obs["elapsed_ms"]
    # A zero cutoff means still active at the 182 s observation horizon.
    # allow for channel acquisition, alignment to the last voice superframe and 50 ms sampling
    cutoff = ((time+500)//1000 if obs["timeout"] else 0)
    if not obs["timeout"] and not obs["stillTx"]:
        raise RuntimeError("transmission ended for another reason")
    lim = ref[f"limit{target}_{own}"]
    expected = [own or initial,target,lim,lim,lim]
    got = [obs["initial"],obs["selected"],obs["view"],obs["applied"],cutoff]
    record(name,args,expected,got,f'initial, chosen, view, call config, cutoff (s). Observed {time} ms, '+
           ("timeout" if obs["timeout"] else "still TX at horizon"))

def state(name,keys,checks,note):
    if not wanted(name):
        return
    for layout in "KM":
        args = [layout,"D",keys]
        target = name+"-"+layout
        text = call(target,args)
        frames = []
        for line in text.split("\n"):
            if line.startswith("step="):
                m = re.match(r"step=\d+ view screen=(\w+) depth=(\d+) focus=(\d+) label='(.*?)' toast='(.*?)' display=(.*)",line)
                if not m:
                    raise ValueError(line)
                frames.append(dict(screen=m[1],depth=int(m[2]),focus=int(m[3]),label=m[4],toast=m[5],display=m[6]))
            if line.startswith("STATE "):
                frames[-1].update({k:int(v) for k,v in re.findall(r"(\w+)=(\d+)",line)})
        if len(frames)!=len(checks):
            raise RuntimeError(f"{name} needs {len(checks)} frames, got {len(frames)}")
        expect,got={},{}
        for i,(frame,checks_at_step) in enumerate(zip(frames,checks),1):
            for k,v in checks_at_step.items():
                field = str(i)+"."+k
                expect[field] = v
                if k in ("display","toast"):
                    got[field] = v if v in frame[k] else frame[k]
                else:
                    got[field] = frame[k]
        record(target,args,expect,got,note)

state("S8","o73doooo.BP.pr.",[dict(label="TX timeout",display="[30 s]",tot=30,applied=30),
      dict(tx=1,display="0:30",applied=30),dict(tot=30,applied=30)],"Menu change, TX display and reloaded setting")
mon = dict(ch=4,latch=1,monitor=1,filter=1,display="[DMon]",**{"def":1})
state("S9","o73ddddddddo.Br.J.",[dict(label="Monitor by default",display="[On]"),mon,
      dict(rx=1,dst=888,filter=1,played=1,other=0)],"Enable monitor through Settings, reboot, receive unrelated TG 888")
state("S10","m.b.X.Y.J.",[mon,dict(latch=0,filter=0,**{"def":1}),dict(ch=1),mon,
      dict(rx=1,dst=888,played=1,other=0)],"Back suppresses monitor for this visit only")
state("S11","r.J.",[dict(latch=0,monitor=0,filter=0,**{"def":0}),dict(rx=1,filter=0,played=0,other=1,dst=888)],
      "Default off control on the same unrelated TG")

tg9 = ref["selected9"]
stepped = dict(tg=tg9,manual=1,display="TG 9")
ptt9 = dict(tx=1,dst=tg9)
ptt201 = dict(tx=1,dst=ref["other9"])
stored = dict(writes=1,writeCh=4,saved=3)
state("K1","o78ddoo.Bu.Os.P.pXY.P.",[dict(label="Up/Down on Home"),stepped,
      dict(tg=9,toast="Saved to channel",**stored),ptt9,dict(tg=9),ptt9],
      "Step in Talk target mode, long OK on Home, immediate PTT and revisit")
state("K2","Tu*1b.Os.P.pXY.P.",[stepped,dict(toast="Saved to channel",power4=0,**stored),ptt9,
      dict(tg=9,power=0),ptt9],"Stepped target plus temporary power")
state("K3","Hd.Os.P.pXY.P.",[dict(label="TG 9 Local"),dict(toast="Default now",**stored),
      ptt9,dict(tg=9),ptt9],"Permanent contact through picker, no dual watch")
state("K4","Tu.b.",[stepped,dict(tg=201,manual=0,writes=0)],"Undo temporary target")
for i,(symbol,ms) in enumerate([("e",600),("E",610),("O",800)],5):
    state("K"+str(i),"Tu"+symbol+".",[dict(press=1+ref[f"press{ms}"],hold=ref[f"hold{ms}"],
          repeat=0,tg=9,screen="hub" if ms==600 else "home")],f"OK raw hold {ms} ms after Up")
state("K8","TU.",[dict(tg=201,press=0,hold=1,repeat=2,writes=0)],"Up 880 ms cycles 201, 9, private, 201")
state("K9","Tu*.Os.P.pXY.P.",[dict(screen="quick"),dict(toast="Saved to channel",**stored),ptt9,
      dict(tg=9),ptt9],"Save stepped target from Quick")

draft = dict(screen="group",label="Brightness",focus=0,display="<50%>",bright=100,backlight=100)
def brightness(n):
    return dict(bright=n, backlight=n)
state("M1","o72o50.C.b.b.B.r.",[draft,dict(rx=1,**draft),dict(label="Brightness",display="[100%]",**brightness(ref["cancel"])),
      dict(screen="settings",depth=2,focus=1,label="Display"),dict(depth=0,screen="home"),brightness(100)],
      "Incoming DMR call during edit, cancel, Back to parent, long Back, restart")
state("M2","o72o50.C.o.B.r.",[draft,dict(rx=1,**draft),dict(display="[50%]",**brightness(ref["confirm50"])),
      dict(depth=0),brightness(50)],"Same interruption, confirm then reboot")
state("M3","o72o50.B.o72.r.",[draft,dict(screen="home",depth=0,**brightness(100)),dict(display="[100%]"),brightness(100)],
      "Hold Back mid-edit and reopen")
state("M4","o71ddddddddd.o.Br.",[dict(label="Voice prompts",voice=0),dict(toast="not in this build",voice=0),
      dict(voice=0)],"Unavailable voice prompt toggle")
for i,v in enumerate([0,10,55,100,110],5):
    expected = ref[f"confirm{v}"]
    frame = brightness(expected)
    if v!=expected:
        frame.update(toast="Not changed")
    state("M"+str(i),"o72o"+str(v)+"o.Br.",[frame,brightness(expected)],"Typed brightness "+str(v)+" percent")

# Distinguish switching to the already watched channel from replacing an occupied pane.
zoneB = dict(a=4,b=6,on=1,sel=1,uisel=1)
inB = dict(a=4,b=1,on=1,sel=1,uisel=1)
state("D1","Z.o4u.o.P.",[zoneB,dict(label="Local"),dict(a=4,b=6,sel=0,uisel=0,toast="Talking on A"),
      dict(ch=4,**ptt201)],"Zones menu collision selects A per design section 4")
state("D2","Z.-.P.",[zoneB,inB,dict(tx=1,ch=1,sel=1)],"Zone key skips A")
state("D3","Z.#3uouod.o.P.",[zoneB,dict(label="1 Simplex"),inB,dict(tx=1,ch=1,sel=1)],"Explicit B picker")
state("D4","Z.o4do.P.",[zoneB,dict(a=4,b=7,sel=1,uisel=1),dict(tx=1,ch=7,sel=1)],"Menu without collision")
state("D5","ZV.1.46550.o.P.",[dict(bvfo=1,at=0),dict(screen="home",bvfo=1),dict(display="146.550"),
      dict(a=4,bHz=146550000,bvfo=1),dict(vfo=1,hz=146550000,tx=1,sel=1)],"Mixed VFO and memory input")
rxA = dict(rx=1,sel=1,at=0,rxSide=0,talkback=0)
state("D6","F.*1.bP.pA.P.",[rxA,dict(screen="quick",uiPower=0),dict(ch=4,txPower=0,**ptt201),
      dict(sel=0),dict(tx=1,ch=1,txPower=1)],"Quick power applied on B while A receives, no permanent save")
state("D7","F*1w.Os.bP.",[dict(uiPower=0,display="[~L]",**rxA),dict(toast="Saved to channel",uiHold=4,
      writeCh=4,power4=ref["selected0"]),dict(txPower=0,ch=4,**ptt201)],"Save B power while receiver is on FM A")
state("D8","F.Hd.Os.P.",[rxA,dict(label="TG 9 Local"),dict(toast="Default now",uiHold=4,contact1=0,**stored),
      dict(ch=4,**ptt9)],"Save B target while FM A is receiving")
pair = [dict(label="TG 9 Local"),dict(uiHold=4,contact1=1,toast="Default now",**stored),
        dict(ch=4,**ptt9),dict(sel=0),dict(ch=1,**ptt201)]
for i,pause in enumerate(["","tt"],9):
    state("D"+str(i),"DHd."+pause+"Os.P.pA.P.",pair,f"Two DMR channels, wait {50*len(pause)} ms before holding OK")
for i,pause in enumerate(["","tt"],11):
    state("D"+str(i),"D*1."+pause+"Os.bP.",[dict(uiPower=0),dict(uiHold=4,writeCh=4,power1=ref["other0"],
          power4=ref["selected0"],toast="Saved to channel"),dict(ch=4,txPower=0,**ptt201)],"Save B power in two-DMR watch")
for n in range(8):
    state("W"+str(n),"I*7A.Hd."+"t"*n+"Os.P.pA.P.",[dict(sel=1,a=1,b=4)]+pair,
          f"Start dual watch with keys, wait {50*n} ms before OK")
# Two-sample debounce and a queued picker save interrupted by a new Home choice.
for symbol, ms in [("j",10), ("k",20)]:
    state(f"K{ms}ms",symbol+".",[dict(press=ref[f"press{ms}"],hold=0,repeat=0,
          screen="hub" if ms==20 else "home")],"Aligned OK pulse, 10 ms scans")
state("Qkeys","THdO.u.s.P.",[dict(tg=9,writes=0),dict(tg=9991234,manual=1,private=1,toast="Talking to Joe"),
      dict(tg=9991234,manual=1,private=1,**stored),dict(tx=1,dst=9991234)],
      "Queue permanent TG 9, step to private Joe before the storage worker runs, then call")


def probe(name,args,expect,note):
    if wanted(name):
        text = call(name,args)
        values = {k:int(v) for k,v in re.findall(r"(\w+)=(\d+)",text)}
        record(name,args,expect,{k:values[k] for k in expect},note)


for cross in (0,1):
    for late in (0,1):
        ch = 1 if cross else 4
        probe(f"Q{cross}{late}",["queued",str(cross),str(late)],
              dict(queued=4,active=ch,newer=888,beforeWrites=1-late,writeCh=4,contactA=1,contactB=3,
                   writes=1,txCh=ch,dst=ref[f"newer{ch}"]),
              "B saves 9. Newer TG 888 on "+("A" if cross else "B")+(" before" if late else " after")+" completion")
for side in (0,1):
    for debug in (0,1):
        common = dict(selected=1,tuned=side,link=debug,onB=4,writes=0)
        probe(f"Em{side}{debug}",["stop",str(side),str(debug),"1"],
              dict(**common,monitorA=1,latch=ref["offB"],hearing=0,filter=0,played=0,other=1,callerTG=888),
              "Only A hears all. Stop on B and present unrelated TG 888")
        probe(f"Et{side}{debug}",["stop",str(side),str(debug),"0"],
              dict(**common,monitorA=0,target=ref["keepTG"],manual=1,power=ref["keepPower"],txCh=4,
                   dst=ref["keepTG"],txPower=ref["keepPower"],revisit=201,restoredPower=2),
              "Keep-selected policy of radioFeaturesTest, plus a leave-and-return control")

(out/"cases.json").write_text(json.dumps(rows,indent=2)+"\n")
print(len(rows),"cases",sum(r["outcome"]=="DIFF" for r in rows),"differences")

# Require the exact known discrepancies, including the values. DIFF means a
# mismatch with the documented rule, even if it is expected on the pinned base.
def changes(row):
    a,b = row["expected"],row["observed"]
    return b if isinstance(a,list) else {k:v for k,v in b.items() if v!=a[k]}

known = {
    "S1":[180,30,30,180,180], "S2":[30,60,60,30,30], "S3":[180,0,0,180,180], "S4":[0,30,30,0,0],
    "S8":{"1.applied":180,"2.applied":180},
    "K1":{"3.toast":"Nothing to save","3.writes":0,"3.writeCh":0,"3.saved":1,"5.tg":201,"6.dst":201},
    "K2":{"2.saved":1,"4.tg":201,"5.dst":201},
    "K9":{"2.toast":"Nothing to save","2.writes":0,"2.writeCh":0,"2.saved":1,"4.tg":201,"5.dst":201},
    "D7":{"2.writeCh":1,"2.power4":2,"3.txPower":2},
    "D8":{"3.contact1":3,"3.writeCh":1,"3.saved":1,"4.dst":201},
    "D9":{"2.contact1":3,"2.writeCh":1,"2.saved":1,"3.dst":201,"5.dst":9},
    "Qkeys":{"3.tg":9,"3.manual":0,"3.private":0,"4.dst":9},
    "Q01":{"dst":9}, "Q11":{"dst":201},
    "Em00":{"latch":1,"hearing":1,"filter":1,"played":1,"other":0},
    "Et01":{"target":201,"manual":0,"power":2,"dst":201,"txPower":2},
}
known["D12"] = known["D7"]
known["Em01"] = known["Em00"]
for i in (3,4,5):
    known[f"W{i}"] = {"3.contact1":3,"3.writeCh":1,"3.saved":1,"4.dst":201,"6.dst":9}

remaining = {"1844":{"Qkeys","Q01","Q11"}, "1845":set(), "1846":{"Et01"}, "base":set(known)}
# #1859 preserves later target choices. #1846 keeps monitor on its own side.
remaining["main"] = set(known) - {"Qkeys", "Q01", "Q11", "Em00", "Em01"}
# With #1859 the first PTT on B uses its temporary TG 9 even when the
# underlying save went to A. A's later PTT still exposes the wrong write.
if profile == "main":
    known["D8"] = {"3.contact1":3, "3.writeCh":1, "3.saved":1}
    known["D9"] = {"2.contact1":3, "2.writeCh":1, "2.saved":1, "5.dst":9}
    for i in (3,4,5):
        known[f"W{i}"] = {**known["D8"], "6.dst":9}
remaining["1867+1859"] = set()
remaining["1867"] = remaining["1844"]
remaining["1867-base"] = remaining["1867"] | {"D7", "D8", "D9", "D12", "W3", "W4", "W5"}
if len(rows) != {"main":109,"base":109,"1844":38,"1867":38,"1867-base":38,"1867+1859":38,"1845":9,"1846":8}[profile]:
    raise SystemExit("incomplete replay")
found = {r["name"]:changes(r) for r in rows if r["outcome"]=="DIFF"}
expected = {}
for name in remaining[profile]:
    for suffix in (("-K","-M") if name.startswith(("D","W","K","S8","Qkeys")) else ("",)):
        expected[name+suffix]=known[name]
if found != expected:
    for name in sorted(found.keys() | expected.keys()):
        if found.get(name) != expected.get(name):
            print(name, "expected differences", expected.get(name), "found", found.get(name))
    raise SystemExit("unexpected comparison result")
print("All observations accounted for on",profile)
