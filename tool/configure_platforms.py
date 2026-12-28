"""Adds the permissions and settings SmartHealth AI needs to the Flutter platform folders.
Run after `flutter create --platforms=android,ios,web .` (the CI workflow does this automatically).
Safe to run more than once."""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def edit(path, fn):
    if not os.path.exists(path):
        print('skip (missing):', path)
        return
    s = open(path, encoding='utf-8').read()
    n = fn(s)
    if n != s:
        open(path, 'w', encoding='utf-8').write(n)
        print('updated', os.path.relpath(path, ROOT))


# ---------------- Android ----------------
ANDROID_PERMS = [
    'android.permission.INTERNET',
    'android.permission.CAMERA',
    'android.permission.RECORD_AUDIO',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION',
    'android.permission.BLUETOOTH_SCAN',
    'android.permission.BLUETOOTH_CONNECT',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.RECEIVE_BOOT_COMPLETED',
    'android.permission.VIBRATE',
    'android.permission.ACTIVITY_RECOGNITION',
    'android.permission.health.READ_STEPS',
    'android.permission.health.READ_HEART_RATE',
    'android.permission.health.READ_RESTING_HEART_RATE',
    'android.permission.health.READ_SLEEP',
    'android.permission.health.READ_OXYGEN_SATURATION',
    'android.permission.health.READ_BLOOD_PRESSURE',
    'android.permission.health.READ_BLOOD_GLUCOSE',
    'android.permission.health.READ_WEIGHT',
]
LEGACY_BT = '''    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
'''
QUERIES = '''    <queries>
        <package android:name="com.google.android.apps.healthdata" />
        <intent><action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE" /></intent>
        <intent><action android:name="android.intent.action.PROCESS_TEXT" /><data android:mimeType="text/plain" /></intent>
        <intent><action android:name="android.intent.action.DIAL" /></intent>
        <intent><action android:name="android.intent.action.SENDTO" /><data android:scheme="smsto" /></intent>
        <intent><action android:name="android.speech.RecognitionService" /></intent>
        <intent><action android:name="android.intent.action.TTS_SERVICE" /></intent>
    </queries>
'''
RATIONALE = '''            <intent-filter>
                <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE" />
            </intent-filter>
'''
ALIAS = '''        <activity-alias
            android:name="ViewPermissionUsageActivity"
            android:exported="true"
            android:targetActivity=".MainActivity"
            android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
            <intent-filter>
                <action android:name="android.intent.action.VIEW_PERMISSION_USAGE" />
                <category android:name="android.intent.category.HEALTH_PERMISSIONS" />
            </intent-filter>
        </activity-alias>
'''


def manifest(s):
    for p in ANDROID_PERMS:
        if p not in s:
            s = re.sub(r'(<manifest[^>]*>\n)', r'\1' + f'    <uses-permission android:name="{p}" />\n', s, count=1)
    if 'android.permission.BLUETOOTH"' not in s:
        s = re.sub(r'(<manifest[^>]*>\n)', r'\1' + LEGACY_BT, s, count=1)
    if 'com.google.android.apps.healthdata' not in s:
        s = s.replace('</manifest>', QUERIES + '</manifest>')
        s = re.sub(r'\s*<queries>\s*<intent>\s*<action android:name="android.intent.action.PROCESS_TEXT"/>\s*<data android:mimeType="text/plain"/>\s*</intent>\s*</queries>', '', s)
    if 'ACTION_SHOW_PERMISSIONS_RATIONALE" />\n            </intent-filter>' not in s:
        s = s.replace('            <intent-filter>\n                <action android:name="android.intent.action.MAIN"/>', RATIONALE + '            <intent-filter>\n                <action android:name="android.intent.action.MAIN"/>', 1)
    if 'ViewPermissionUsageActivity' not in s:
        s = s.replace('    </application>', ALIAS + '    </application>', 1)
    s = s.replace('android:label="smarthealth_ai"', 'android:label="SmartHealth AI"')
    return s


edit(f'{ROOT}/android/app/src/main/AndroidManifest.xml', manifest)


def gradle(s):
    s = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 26', s)
    s = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 26', s)
    # Android lint crashes on some plugins (List.removeLast on JDK 17); it is only a style checker
    if 'checkReleaseBuilds' not in s:
        if '.kts' in CURRENT[0]:
            s = re.sub(r'(^android\s*\{)', r'\1\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }', s, count=1, flags=re.M)
        else:
            s = re.sub(r'(^android\s*\{)', r'\1\n    lintOptions {\n        checkReleaseBuilds false\n        abortOnError false\n    }', s, count=1, flags=re.M)
    # flutter_local_notifications needs Java 8+ API desugaring
    if 'CoreLibraryDesugaring' not in s and 'coreLibraryDesugaring' not in s:
        kts = '.kts' in CURRENT[0]
        if kts:
            s = re.sub(r'(compileOptions\s*\{)', r'\1\n        isCoreLibraryDesugaringEnabled = true', s, count=1)
            dep = '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")'
        else:
            s = re.sub(r'(compileOptions\s*\{)', r'\1\n        coreLibraryDesugaringEnabled true', s, count=1)
            dep = "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'"
        if re.search(r'^dependencies\s*\{', s, re.M):
            s = re.sub(r'^(dependencies\s*\{)', r'\1\n' + dep.replace('\\', r'\\'), s, count=1, flags=re.M)
        else:
            s += '\ndependencies {\n' + dep + '\n}\n'
    return s


CURRENT = ['']


CURRENT[0] = '.kts'
edit(f'{ROOT}/android/app/build.gradle.kts', gradle)
CURRENT[0] = ''
edit(f'{ROOT}/android/app/build.gradle', gradle)

# health plugin needs FlutterFragmentActivity
for dirpath, _, files in os.walk(f'{ROOT}/android/app/src/main'):
    for f in files:
        if f in ('MainActivity.kt', 'MainActivity.java'):
            edit(os.path.join(dirpath, f), lambda s: s.replace('io.flutter.embedding.android.FlutterActivity', 'io.flutter.embedding.android.FlutterFragmentActivity')
                 .replace(': FlutterActivity()', ': FlutterFragmentActivity()').replace('extends FlutterActivity', 'extends FlutterFragmentActivity'))

# R8: ML Kit text recognition references optional script packs (Chinese, Devanagari, Japanese, Korean)
# that we don't ship. Flutter's Gradle plugin picks up android/app/proguard-rules.pro automatically.
PROGUARD = """# SmartHealth AI
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
"""
if os.path.isdir(f'{ROOT}/android/app'):
    pg = f'{ROOT}/android/app/proguard-rules.pro'
    old = open(pg).read() if os.path.exists(pg) else ''
    if 'mlkit.vision.text.chinese' not in old:
        open(pg, 'w').write(old + PROGUARD)
        print('wrote android/app/proguard-rules.pro')

# home-screen widget (D5)
RECEIVER = '''        <receiver android:name=".SmartHealthWidgetProvider" android:exported="false">
            <intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE" /></intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/smarthealth_widget_info" />
        </receiver>
'''
edit(f'{ROOT}/android/app/src/main/AndroidManifest.xml',
     lambda s: s if 'SmartHealthWidgetProvider' in s else s.replace('    </application>', RECEIVER + '    </application>', 1))
W = f'{ROOT}/tool/android_widget'
res = f'{ROOT}/android/app/src/main/res'
if os.path.isdir(res):
    for sub, f in [('layout', 'smarthealth_widget.xml'), ('drawable', 'smarthealth_widget_bg.xml'), ('xml', 'smarthealth_widget_info.xml')]:
        os.makedirs(f'{res}/{sub}', exist_ok=True)
        open(f'{res}/{sub}/{f}', 'w').write(open(f'{W}/{f}').read())
    for dirpath, _, files in os.walk(f'{ROOT}/android/app/src/main'):
        if 'MainActivity.kt' in files:
            pkg = re.search(r'^package\s+([\w.]+)', open(os.path.join(dirpath, 'MainActivity.kt')).read(), re.M).group(1)
            open(os.path.join(dirpath, 'SmartHealthWidgetProvider.kt'), 'w').write(open(f'{W}/SmartHealthWidgetProvider.kt').read().replace('PACKAGE_NAME', pkg))
            print('home widget added to', pkg)

# ---------------- iOS ----------------
IOS_KEYS = {
    'NSBluetoothAlwaysUsageDescription': 'SmartHealth AI connects to your Bluetooth glucometer and blood pressure machine to read your measurements.',
    'NSCameraUsageDescription': 'The camera is used for eyelid, skin and meter-screen photos. Photos are analysed on your phone and not uploaded.',
    'NSMicrophoneUsageDescription': 'The microphone records cough and breathing sounds for the breathing check. Sound is analysed on your phone.',
    'NSSpeechRecognitionUsageDescription': 'Speech recognition lets you ask Sehat Saathi questions and log meals by voice.',
    'NSLocationWhenInUseUsageDescription': 'Your location is only added to an SOS message to your family when you press SOS.',
    'NSHealthShareUsageDescription': 'SmartHealth AI reads steps, heart rate, sleep, oxygen, blood pressure and glucose from Apple Health to improve your risk results.',
    'NSHealthUpdateUsageDescription': 'SmartHealth AI can save your readings to Apple Health.',
    'NSPhotoLibraryUsageDescription': 'Choose a photo of your lab report or meter screen.',
    'NSMotionUsageDescription': 'The motion sensor counts chair stands in the sit-to-stand test.',
}


def plist(s):
    add = ''
    for k, v in IOS_KEYS.items():
        if f'<key>{k}</key>' not in s:
            add += f'\t<key>{k}</key>\n\t<string>{v}</string>\n'
    if add:
        s = s.replace('</dict>\n</plist>', add + '</dict>\n</plist>')
    s = s.replace('<string>Smarthealth Ai</string>', '<string>SmartHealth AI</string>')
    return s


edit(f'{ROOT}/ios/Runner/Info.plist', plist)

ent = f'{ROOT}/ios/Runner/Runner.entitlements'
if os.path.isdir(f'{ROOT}/ios/Runner') and not os.path.exists(ent):
    open(ent, 'w').write('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>com.apple.developer.healthkit</key>
\t<true/>
\t<key>com.apple.developer.healthkit.access</key>
\t<array/>
</dict>
</plist>
''')
    print('created ios/Runner/Runner.entitlements (enable HealthKit capability in Xcode when signing)')

# google_mlkit_text_recognition needs iOS 15.5+
IOS_MIN = '15.5'
PODFILE = '''platform :ios, '%s'

ENV['COCOAPODS_DISABLE_STATS'] = 'true'

project 'Runner', {
  'Debug' => :debug,
  'Profile' => :release,
  'Release' => :release,
}

def flutter_root
  generated_xcode_build_settings_path = File.expand_path(File.join('..', 'Flutter', 'Generated.xcconfig'), __FILE__)
  unless File.exist?(generated_xcode_build_settings_path)
    raise "#{generated_xcode_build_settings_path} must exist. If you're running pod install manually, make sure flutter pub get is executed first"
  end

  File.foreach(generated_xcode_build_settings_path) do |line|
    matches = line.match(/FLUTTER_ROOT\\=(.*)/)
    return matches[1].strip if matches
  end
  raise "FLUTTER_ROOT not found in #{generated_xcode_build_settings_path}. Try deleting Generated.xcconfig, then run flutter pub get"
end

require File.expand_path(File.join('packages', 'flutter_tools', 'bin', 'podhelper'), flutter_root)

flutter_ios_podfile_setup

target 'Runner' do
  use_frameworks!

  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  target 'RunnerTests' do
    inherit! :search_paths
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '%s'
    end
  end
end
''' % (IOS_MIN, IOS_MIN)

pod = f'{ROOT}/ios/Podfile'
if os.path.isdir(f'{ROOT}/ios'):
    if not os.path.exists(pod):
        open(pod, 'w').write(PODFILE)
        print('created ios/Podfile (iOS %s)' % IOS_MIN)
    else:
        edit(pod, lambda s: re.sub(r"#?\s*platform :ios, '[0-9.]+'", "platform :ios, '%s'" % IOS_MIN, s))
    edit(f'{ROOT}/ios/Runner.xcodeproj/project.pbxproj',
         lambda s: re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = %s;' % IOS_MIN, s))

# ---------------- Splash (teal, no white flash) ----------------
SPLASH = '<item><color android:color="#0E7C86"/></item>'
for lb in [f'{ROOT}/android/app/src/main/res/drawable/launch_background.xml', f'{ROOT}/android/app/src/main/res/drawable-v21/launch_background.xml']:
    edit(lb, lambda s: s if '#0E7C86' in s else re.sub(r'<item android:drawable="[^"]*"\s*/>', SPLASH, s, count=1))
edit(f'{ROOT}/ios/Runner/Base.lproj/LaunchScreen.storyboard',
     lambda s: re.sub(r'<color key="backgroundColor"[^/]*/>',
                      '<color key="backgroundColor" red="0.0549" green="0.4863" blue="0.5255" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>', s))

# ---------------- Web ----------------
def index(s):
    s = re.sub(r'<title>.*?</title>', '<title>SmartHealth AI</title>', s)
    s = s.replace('content="A new Flutter project."', 'content="SmartHealth AI - offline health screening for rural Pakistan"')
    if 'theme-color' not in s:
        s = s.replace('</head>', '  <meta name="theme-color" content="#0E7C86">\n</head>')
    # teal page while the web app loads (no white flash)
    if 'background:#0E7C86' not in s:
        s = s.replace('</head>', '  <style>html,body{background:#0E7C86;margin:0}</style>\n</head>')
    return s


edit(f'{ROOT}/web/index.html', index)
edit(f'{ROOT}/web/manifest.json', lambda s: s.replace('"name": "smarthealth_ai"', '"name": "SmartHealth AI"')
     .replace('"short_name": "smarthealth_ai"', '"short_name": "SmartHealth"').replace('"#0175C2"', '"#0E7C86"')
     .replace('"description": "A new Flutter project."', '"description": "Offline health screening for rural Pakistan"'))
print('done')
