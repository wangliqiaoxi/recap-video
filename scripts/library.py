import datetime as dt
import filecmp
import json
import re
import subprocess
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from PIL import Image

HERE=Path(__file__).resolve().parent
PHOTOS={'.jpg','.jpeg','.heic','.heif','.png','.webp','.tiff','.tif'}
VIDEOS={'.mp4','.mov','.m4v'}
AUDIO={'.wav','.mp3','.aac','.m4a','.aiff','.aif','.flac'}

def load(path,default=None):
    return json.loads(path.read_text()) if path.exists() else default

def write(path,obj):
    path.write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')

def native(p,name):
    src=HERE/(name+'.swift')
    binary=p/'cache'/name
    binary.parent.mkdir(parents=True,exist_ok=True)
    if not binary.exists() or binary.stat().st_mtime<src.stat().st_mtime:
        subprocess.run(['swiftc','-O','-suppress-warnings',src,'-o',binary],check=True)
    return binary

def stamp(row,path):
    original=row.get('stamp','')
    if re.match(r'^\d{4}[:-]\d\d[:-]\d\d',original):
        return original[:10].replace(':','-')+' '+original[11:19],'metadata'
    match=re.search(r'DJI_(\d{14})_',path.name,re.I)
    if match:
        return dt.datetime.strptime(match[1],'%Y%m%d%H%M%S').isoformat(' '),'filename'
    return dt.datetime.fromtimestamp(path.stat().st_mtime).isoformat(' ',timespec='seconds'),'mtime'

def signature(path):
    with Image.open(path) as im:
        im=im.convert('L').resize((9,8))
        a=list(im.getdata())
        return sum((a[j+1]>a[j])<<i for i,j in enumerate(k for k in range(72) if k%9!=8))

def scan(p,sources):
    catalog=load(p/'library.json',{'project':uuid.uuid4().hex,'items':[],'music':[]})
    items=catalog['items']
    bypath={r['path']:r for r in items}
    thumbs=p/'thumbs'
    thumbs.mkdir(parents=True,exist_ok=True)
    batch=[]
    for source in sources:
        root=Path(source).expanduser().resolve(strict=True)
        if root==p or p in root.parents: raise SystemExit('项目和素材目录请分开')
        for f in sorted(root.rglob('*')) if root.is_dir() else [root]:
            ext=f.suffix.lower()
            if ext not in PHOTOS|VIDEOS|AUDIO or p in f.parents or f.name.startswith('.') or not f.is_file():continue
            if ext in AUDIO:
                if str(f) not in catalog['music']:catalog['music'].append(str(f))
                continue
            stat=f.stat()
            r=bypath.get(str(f))
            if r and (r['size'],r['modified'])==(stat.st_size,stat.st_mtime_ns) and r['frames']:continue
            if not r:
                r={'id':f'{len(items)+1:04d}','path':str(f)}
                items.append(r);bypath[str(f)]=r
            else:
                r={'id':r['id'],'path':str(f)}
                items[int(r['id'])-1]=bypath[str(f)]=r
            r.update(video=ext in VIDEOS,size=stat.st_size,modified=stat.st_mtime_ns)
            batch.append(r)
    for i in range(0,len(batch),40):
        chunk=batch[i:i+40]
        rows=subprocess.check_output([native(p,'scan'),thumbs],input=json.dumps(chunk).encode()).splitlines()
        for r,line in zip(chunk,rows,strict=True):
            r.update(json.loads(line))
            r['time'],r['origin']=stamp(r,Path(r['path']))
            r['date']=r['time'][:10]
            if r['frames']:
                r['signature']=signature(thumbs/(r['frames'][0]['key']+'.jpg'))
        print(f'已抽帧 {i+len(chunk)}/{len(batch)}',flush=True)
    sizes={};photos=[]
    for r in items:
        r.pop('duplicate',None);r.pop('similar',None)
        if not r['frames']:continue
        group=sizes.setdefault(r['size'],[])
        for old in group:
            if Path(old['path']).exists() and Path(r['path']).exists() and filecmp.cmp(old['path'],r['path'],shallow=False):
                r['duplicate']=old['id'];break
        if 'duplicate' in r:continue
        group.append(r)
        if not r['video']:
            for old in reversed(photos):
                if (r['signature']^old['signature']).bit_count()<=5:
                    r['similar']=old['id'];break
            photos.append(r)
    write(p/'library.json',catalog)
    print('总数',len(items),'新增或更新',len(batch),'完全相同',sum('duplicate' in r for r in items),'不可读',[r['id'] for r in items if not r['frames']],'音频',len(catalog['music']))

def state(p):
    lib=load(p/'library.json')
    if not lib:raise SystemExit('先执行 scan')
    recommendations=load(p/'curation.json',{})
    saved=load(p/'choices.json',{})
    result=[]
    for item in lib['items']:
        key=item['id']
        base={'keep':False,'label':'','note':'','start':0,'date':item['date']}
        base.update(recommendations.get(key,{}))
        edits=saved.get(key,{})
        row={**item,**base,**edits,'manual':'keep' in edits,'recommended':base['keep']}
        row['dated']='date' in edits or 'date' in recommendations.get(key,{})
        row['name']=Path(item['path']).name
        row['online']=Path(item['path']).is_file()
        result.append(row)
    return {'project':lib['project'],'items':sorted(result,key=lambda r:(r['date'],r['time'],r['id'])),'changes':saved}

def save(p,doc):
    lib=load(p/'library.json')
    items={r['id']:r for r in lib['items']}
    if doc['project']!=lib['project']:raise ValueError('清单来自另一个项目')
    for key,change in doc['changes'].items():
        r=items[key]
        if set(change)-{'keep','note','date','label','start'}: raise ValueError(key)
        if 'keep' in change and type(change['keep'])!=bool:raise ValueError(key)
        if 'date' in change:dt.date.fromisoformat(change['date'])
        if 'start' in change and not 0<=change['start']<r.get('duration',1):raise ValueError('入点超出视频')
        if any(not isinstance(change[f],str) for f in ['note','label'] if f in change):raise ValueError(key)
    write(p/'choices.json',doc['changes'])

def serve(p,port):
    class Handler(BaseHTTPRequestHandler):
        def reply(self,mime,data):
            self.send_response(200)
            self.send_header('Content-Type',mime)
            self.send_header('Cache-Control','no-store')
            self.send_header('Content-Length',str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        def do_GET(self):
            if self.path=='/':
                self.reply('text/html; charset=utf-8',(HERE.parent/'assets/panel.html').read_bytes())
            elif self.path=='/state':
                doc=state(p)
                for r in doc['items']:
                    for k in ('path','gps','signature'):r.pop(k,None)
                self.reply('application/json',json.dumps(doc,ensure_ascii=False).encode())
            elif re.fullmatch(r'/thumbs/[0-9_]+\.jpg',self.path) and (p/self.path[1:]).is_file():
                self.reply('image/jpeg',(p/self.path[1:]).read_bytes())
            else:self.send_error(404)
        def do_POST(self):
            if self.path!='/save' or self.headers.get_content_type()!='application/json':
                self.send_error(400);return
            try:save(p,json.loads(self.rfile.read(int(self.headers['Content-Length']))))
            except (KeyError,ValueError,TypeError,AttributeError):
                self.send_error(400);return
            self.reply('application/json',b'{}')
        def log_message(self,*args):pass
    state(p)
    srv=ThreadingHTTPServer(('127.0.0.1',port),Handler)
    print(f'http://127.0.0.1:{srv.server_port}/',flush=True)
    srv.serve_forever()

def overview(p):
    rows=state(p)['items']
    from PIL import ImageDraw
    folder=p/'overview'
    folder.mkdir(exist_ok=True)
    for start in range(0,len(rows),48):
        page=rows[start:start+48]
        sheet=Image.new('RGB',(8*168,((len(page)+7)//8)*166),'#151b1d')
        draw=ImageDraw.Draw(sheet)
        for i,r in enumerate(page):
            x=i%8*168;y=i//8*166
            if r['frames']:
                frame=r['frames'][len(r['frames'])//2]
                with Image.open(p/'thumbs'/(frame['key']+'.jpg')) as im:
                    im.thumbnail((164,142))
                    sheet.paste(im,(x+(168-im.width)//2,y))
            text='#'+r['id']+' '+r['date'][5:]+('  %.1fs'%r['duration'] if r['video'] else '')
            draw.text((x+5,y+144),text,fill='#ffd488' if r['keep'] else 'white')
        sheet.save(folder/f'{start//48+1:03d}.jpg',quality=91)
    print(folder,len(rows),'份素材')
