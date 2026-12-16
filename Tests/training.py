import plistlib,subprocess,tempfile,pathlib,shutil
m='net.countrymania.morse'
s='com.whitewhalesoft.MorseCodeAudioDecoder'
def file(r,id):return root/r/'Library/Containers'/('CCCCCCCC-AAAA-BBBB-CCCC-DDDDDDDDDDDD' if r=='B' and id==m else id)/'Data/Library/Preferences'/(id+'.plist')
def change(r,i):
 for id in [m,s]:
  f=file(r,id);f.parent.mkdir(parents=True,exist_ok=True)
  d={'keep':r, 'flutter.last_level_id':str(i)} if id==m else {'keep':r,'practice.spacedReview.v1':bytes([i])}
  subprocess.run(["defaults","import",str(f.with_suffix("")),"-"],input=plistlib.dumps(d),check=True)
def run(r):
 subprocess.run(['./build/training-test','--fixture',str(root/r),r],check=True)
def send(r,b):
 f=root/b/'Library/Application Support/MacPairWatch/Příchozí/MorseMania'/('Poslední-'+r+'.json')
 f.parent.mkdir(parents=True,exist_ok=True);shutil.copy(root/r/'MacPairWatch-Export/Trenink-Auto.json',f)
def check(r,a,b):
 for id in [m,s]:
  d=plistlib.loads(file(r,id).read_bytes());assert d['keep']==r
  assert (d['flutter.last_level_id']==str(a) if id==m else d['practice.spacedReview.v1']==bytes([b]))
with tempfile.TemporaryDirectory() as t:
 root=pathlib.Path(t)
 change('A',1);change('B',2);run('A');run('B');send('A','B');send('B','A');run('A');run('B')
 for r in 'AB':check(r,2,1)
 for r,b,i in [('A','B',3),('B','A',4)]:
  change(r,i);run(r);send(r,b);run(b);check(b,i,i);send(b,r);run(r)
 change('A',5);change('B',6);run('A');run('B');send('A','B');send('B','A');run('A');run('B');check('A',5,5);check('B',6,6)
 print('OK')
