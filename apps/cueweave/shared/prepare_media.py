"""Run on Actions before XcodeGen / Gradle. Derive media from the approved triptych."""
import shutil
import subprocess
from pathlib import Path

base = Path(__file__).resolve().parent
ios = base.parent / 'ios/CueWeave'
android = base.parent / 'android/app/src/main/assets'
android.mkdir(parents=True, exist_ok=True)
for name in ('sample_captions_fixture.json', 'Inter-LICENSE.txt'):
    shutil.copyfile(base / name, android / name)

def render(name, *args):
    subprocess.run(['ffmpeg','-loglevel','error','-y','-i',str(base/'footage.png'),
                    *args,str(ios/name)],check=True)
    shutil.copyfile(ios/name, android/name)

render('alpine.jpg','-vf','crop=524:930:574:4','-frames:v','1','-q:v','2')
render('demo.mp4','-vf',
       "crop=524:930:16:4,scale=2160:3840,zoompan=z='1+0.04*on/2700':x='iw/2-iw/zoom/2':y='ih/2-ih/zoom/2':d=2700:s=1080x1920:fps=60,format=yuv420p",
       '-c:v','libx264','-crf','22','-maxrate','1800k','-bufsize','3600k',
       '-preset','veryfast','-threads','3','-movflags','+faststart')
