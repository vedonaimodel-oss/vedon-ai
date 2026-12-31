# Sets the app name, icon, permissions and signing on the new Flutter project.
import pathlib, re, shutil
main = pathlib.Path('android/app/src/main')
m = main / 'AndroidManifest.xml'
t = m.read_text()
t, n = re.subn(r'android:label="[^"]*"', 'android:label="Vedon AI" android:allowBackup="false"', t, count=1)
assert n == 1, 'label not found'
if 'android.permission.INTERNET' not in t:
    t = t.replace('<application', '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
m.write_text(t)
g = pathlib.Path('android/app/build.gradle.kts')
t = g.read_text()
assert 'applicationId = "com.cvvtechnologies.vedon"' in t, 'package name is wrong'
t, n = re.subn(r'\n\s*signingConfig = [^\n]*', '', t)
assert n == 1, 'signing line not found'
g.write_text(t)
res = main / 'res'
for d in res.glob('mipmap-*'):
    shutil.rmtree(d)
V = '<path android:fillColor="#FFB81C" android:pathData="M35,36 L45,36 L54,60 L63,36 L73,36 L58.5,72 L49.5,72 Z"/>'
def vector(body):
    return '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">' + body + '</vector>'
def put(path, text):
    p = res / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + text + '\n')
put('drawable/ic_fore.xml', vector(V))
put('drawable/ic_back.xml', '<shape xmlns:android="http://schemas.android.com/apk/res/android"><solid android:color="#B81D2B"/></shape>')
put('mipmap-anydpi-v26/ic_launcher.xml', '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@drawable/ic_back"/><foreground android:drawable="@drawable/ic_fore"/><monochrome android:drawable="@drawable/ic_fore"/></adaptive-icon>')
put('mipmap-anydpi/ic_launcher.xml', vector('<path android:fillColor="#B81D2B" android:pathData="M54,18 A36,36 0 1,1 53.9,18 Z"/>' + V))
print('Project settings done')
