# Die echte Belvin-App im Emulator: Bedienungshilfe an, Symbol da, Auftrag vom Symbol kommt in der App an und wird beantwortet.
import os, re, subprocess, sys, time
OUT = '/tmp/handsbild'; os.makedirs(OUT, exist_ok=True)
def adb(*a): r = subprocess.run(['adb', *a], capture_output=True); return r.stdout + r.stderr
def sh(c): return adb('shell', c).decode(errors='replace')
n = 0
def pic(name):
    global n; n += 1; open(f'{OUT}/{n:02d}_{name}.png', 'wb').write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
print(sh('getprop ro.product.cpu.abilist'))
r = adb('install', '-g', '--abi', 'arm64-v8a', '-r', sys.argv[1]).decode(); print(r)
if 'Success' not in r: sys.exit('Installieren ging nicht')
print(adb('install', '-r', '/tmp/hands/ziel/build/outputs/apk/debug/ziel-debug.apk').decode())
P = 'io.t24.offline_agent' if 'io.t24.offline_agent' in sh('pm list packages') else re.search(r'package:(io\.t24\.(?!ziel)\S+)', sh('pm list packages io.t24'))[1]
print(P); sh('settings put global window_animation_scale 0; settings put global transition_animation_scale 0')
sh(f'pm grant {P} android.permission.RECORD_AUDIO; pm grant {P} android.permission.POST_NOTIFICATIONS')
sh('logcat -c'); sh(f'monkey -p {P} 1'); time.sleep(45); pic('start')
sh(f'settings put secure enabled_accessibility_services {P}/{P}.JunelsHands; settings put secure accessibility_enabled 1'); time.sleep(3)
sh('input keyevent 3'); time.sleep(2); sh(f'monkey -p {P} 1'); time.sleep(5); pic('zurueck')
sh('am start -n io.t24.ziel/.TargetActivity --es artikel de'); time.sleep(4); pic('symbol')
sh('input tap 980 1545'); time.sleep(2); pic('menue')
sh('input tap 300 1735'); time.sleep(6); pic('zusammenfassen')   # „Das hier zusammenfassen“
time.sleep(12); pic('antwort')
sh('input tap 172 2212'); time.sleep(1); sh('input tap 980 1545'); time.sleep(2); sh('input tap 300 2170'); time.sleep(2)
sh('input text "Oeffne%sEinkaufsliste"'); time.sleep(1); pic('auftrag'); sh('input keyevent 66'); time.sleep(8); pic('sofort')
print(sh(f'dumpsys accessibility | grep -i -m3 junels'))
log = sh('logcat -d'); print('\n'.join(l for l in log.split('\n') if re.search(r'flutter|AndroidRuntime|FATAL|Belvin|junels', l))[-9000:])
