#!/usr/bin/env python3
import sys
sys.dont_write_bytecode=True
import argparse
import math
import subprocess as sp
from pathlib import Path
from library import load,write,native,scan,state,serve,save,overview
from beats import detect,grid

def main():
    parser=argparse.ArgumentParser(description='本机选片与竖屏剪辑')
    actions=parser.add_subparsers(dest='action',required=True)
    for cmd in ['scan','overview','panel','import','plan','render','compress','check']:
        a=actions.add_parser(cmd)
        a.add_argument('project',type=Path)
        if cmd=='scan':a.add_argument('sources',nargs='+')
        if cmd=='panel':a.add_argument('--port',type=int,default=0)
        if cmd=='import':a.add_argument('file',type=Path)
        if cmd in ('plan','render','compress','check'):a.add_argument('version')
        if cmd=='plan':
            a.add_argument('--music',type=Path)
            a.add_argument('--bpm',type=float)
            a.add_argument('--offset',type=float)
            a.add_argument('--seconds',type=float)
            a.add_argument('--ending',default='TO BE CONTINUED')
        if cmd=='compress':a.add_argument('--mbps',type=float,default=4.55)
    args=parser.parse_args()
    p=args.project.expanduser().resolve()
    if args.action=='scan':return scan(p,args.sources)
    if args.action=='overview':return overview(p)
    if args.action=='panel':return serve(p,args.port)
    if args.action=='import':return save(p,load(args.file))
    if not args.version or Path(args.version).name!=args.version or args.version=='..':parser.error('版本名请用单个目录名')
    out=p/'cuts'/args.version
    if args.action=='plan':return plan(p,out,args)
    if args.action=='render':return render(p,out)
    if args.action=='compress':
        dst=out/'small.mp4'
        if dst.exists():raise SystemExit('small.mp4 已存在')
        sp.run([native(p,'compress'),out/'master.mp4',dst,str(int(args.mbps*1e6))],check=True)
    check(p,out)

def selected(p):
    chosen={}
    for r in state(p)['items']:
        if not r['keep']:continue
        key=r.get('duplicate',r['id'])
        if key in chosen:
            old=chosen[key]
            if (r['manual'],r['online'])>(old['manual'],old['online']):chosen[key]=r
            print('完全相同',old['id'],r['id'],'保留',chosen[key]['id'])
        else:chosen[key]=r
    rows=sorted(chosen.values(),key=lambda r:(r['date'],r['time'],r['id']))
    if not rows:raise SystemExit('还没有入选素材，请在面板选择或填写 curation.json')
    return rows

def plan(p,out,args):
    rows=selected(p)
    if out.exists():raise SystemExit('版本已存在，另取版本名或编辑该版 edit.json')
    audio={}
    if args.music:
        audio=detect(p,args.music.expanduser().resolve(strict=True))
    bpm=args.bpm or audio.get('bpm',120)
    offset=args.offset if args.offset is not None else audio.get('anchor',0)
    if bpm<=0 or offset<0:raise SystemExit('请检查 bpm 和 offset')
    shots=[]
    for r in rows:
        shots.append(dict(id=r['id'],date=r['date'].replace('-','.') if r['origin']!='mtime' or r['dated'] else '',
                          label=r['label'],note=r['note'],src=r['start'],beats=4 if r['video'] else 2,
                          layout='fit' if r['width']>r['height'] else 'fill',speed=1,x=.5))
    tail=round(min(4,0.18*args.seconds if args.seconds else 4)*bpm/60)
    if args.seconds:
        count=round(args.seconds*bpm/60)-tail
        if count<len(rows):raise SystemExit('每份至少一拍，请精简选片或延长目标时长')
        weights=[s['beats'] for s in shots]
        scale=count/sum(weights)
        for s,w in zip(shots,weights):s['beats']=max(1,round(w*scale))
        delta=count-sum(s['beats'] for s in shots)
        while delta:
            sign=1 if delta>0 else -1
            i=max((i for i,s in enumerate(shots) if s['beats']+sign>=1),key=lambda i:sign*(weights[i]*scale-shots[i]['beats']))
            shots[i]['beats']+=sign
            delta-=sign
    for s,r in zip(shots,rows):
        if r['video'] and (r['duration']-s['src'])*bpm/60<s['beats']:
            print('入点后可用时长有限，检查尾帧停留',r['id'])
    edit=dict(bpm=bpm,offset=offset,snap=not bool(args.bpm),ending=args.ending,tail=tail,volume=.72,shots=shots)
    out.mkdir(parents=True)
    write(out/'beats.json',audio)
    write(out/'edit.json',edit)
    write(out/'selection.json',load(p/'choices.json',{}))
    print(out/'edit.json',len(rows),'份',round((sum(s['beats'] for s in shots)+tail)*60/bpm,2),'秒')

def schedule(p,out):
    edit=load(out/'edit.json'); data=load(out/'beats.json')
    rows={r['id']:r for r in load(p/'library.json')['items']}
    parts=edit['shots']
    if any(type(v)!=int for v in [edit['tail']]+[s['beats'] for s in parts]):raise SystemExit('请填整数拍数')
    count=sum(s['beats'] for s in parts)+edit['tail']
    if not parts or edit['bpm']<=0 or edit['tail']<0 or edit['offset']<0:raise SystemExit('检查剪辑参数')
    ticks=grid(edit,data,count)
    if data and ticks[-1]+edit['offset']>data['duration']:raise SystemExit('配乐剩余长度不够，请缩短片长、提前起点或换一首')
    timeline=[];lines=[];beat=0
    for i,s in enumerate(parts):
        r=rows[s['id']]
        if not Path(r['path']).is_file() or not r['frames']:raise SystemExit('素材离线或读取失败 '+r['id'])
        if s['beats']<1 or s['speed']<=0 or not 0<=s['x']<=1 or s['layout'] not in ('fill','fit') or not 0<=s['src']<r.get('duration',1):raise SystemExit('检查镜头参数 '+r['id'])
        start=ticks[beat];beat+=s['beats']
        end=ticks[beat]
        if 'cue' in s:
            cue=s['cue']
            if not r['video'] or not 0<=cue['beat']<s['beats'] or not 0<=cue['source']<r['duration']:
                raise SystemExit('检查原声位置 '+r['id'])
            cueTime=ticks[beat-s['beats']+cue['beat']]
            s['src']=cue['source']-(cueTime-start)*s['speed']
            if s['src']<0:raise SystemExit('原声之前没有足够画面，请减少 cue.beat')
        freeze=end-start-(r.get('duration',math.inf)-s['src'])/s['speed']
        if freeze>.08:print('注意尾帧停留',r['id'],round(freeze,2),'秒')
        last=i==len(parts)-1
        timeline.append(dict(n=i+1,f=r['path'],v=r['video'],start=start,end=ticks[-1] if last else end,
           fade=end,src=s['src'],speed=s['speed'],x=s['x'],fit=s['layout']=='fit',text=s['label'].strip(),sub=s['date'],
           id=r['id'],ending=edit['ending'] if last else ''))
        if 'cue' in s:
            timeline[-1]['cue']={'time':cueTime,'source':cue['source']}
        lines.append(f"{int(start//60):02d}:{start%60:05.2f}  #{r['id']}  {s['date']}  {s['label']}  {s['beats']} 拍  原片 {s['src']:.2f}s  {Path(r['path']).name}")
    write(out/'timeline.json',timeline)
    (out/'镜头时间表.txt').write_text('\n'.join(lines)+'\n')
    return edit,data,timeline

def render(p,out):
    master=out/'master.mp4'
    if master.exists():raise SystemExit('此版本已有成片，请另建版本')
    edit,music,seq=schedule(p,out)
    visual=out/'silent.mp4'
    visual.unlink(missing_ok=True)
    sp.run([native(p,'render'),visual,out/'timeline.json'],check=True,stdout=(out/'frames.log').open('w'))
    if music:
        tail=seq[-1]['end']-seq[-1]['fade']
        sp.run([native(p,'mix'),visual,master,music['music'],str(edit['offset']),str(edit['volume']),str(tail),out/'timeline.json'],check=True)
        visual.unlink()
    else:visual.rename(master)
    check(p,out)

def check(p,out):
    seq=load(out/'timeline.json')
    count=round(seq[-1]['end']*30)
    times=[(s['start']+s['fade'])/2 for s in seq]
    times.extend([max(0,seq[-1]['end']-.1)])
    for name in ('master','small'):
        f=out/(name+'.mp4')
        if not f.exists() and name=='small':continue
        for j in range(0,len(times),45):
            sp.run([native(p,'verify'),f,str(count),str(int(bool(load(out/'beats.json')))),out/f'{name}-{j:03d}.jpg',*map(str,times[j:j+45])],check=True)
        print(f,round(f.stat().st_size/1e6,2),'MB')

if __name__=='__main__':main()
