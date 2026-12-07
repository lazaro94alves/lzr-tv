import os
import shutil
import base64

os.makedirs("assets", exist_ok=True)
if os.path.exists("LZR_TV_512x512.png"):
    shutil.copyfile("LZR_TV_512x512.png", "assets/logo.png")
    res_dir = "android/app/src/main/res"
    if os.path.exists(res_dir):
        for pasta in os.listdir(res_dir):
            if pasta.startswith("mipmap-"):
                destino = os.path.join(res_dir, pasta, "ic_launcher.png")
                if os.path.exists(destino):
                    shutil.copyfile("LZR_TV_512x512.png", destino)
    if os.path.exists("web/icons"):
        for icone in ["Icon-192.png", "Icon-512.png", "Icon-maskable-192.png", "Icon-maskable-512.png"]:
            dest_web = os.path.join("web/icons", icone)
            if os.path.exists(dest_web):
                shutil.copyfile("LZR_TV_512x512.png", dest_web)

manifest_path = "android/app/src/main/AndroidManifest.xml"
with open(manifest_path, "r", encoding="utf-8") as f:
    manifest = f.read()

manifest = manifest.replace('android:label="lzr_tv"', 'android:label="LZR TV"')

perms = (
    '    <uses-permission android:name="android.permission.INTERNET"/>\n'
    '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\n'
    '    <uses-permission android:name="android.permission.WAKE_LOCK"/>\n'
)
if "android.permission.INTERNET" not in manifest:
    manifest = manifest.replace("<application", perms + "    <application", 1)

if "usesCleartextTraffic" not in manifest:
    manifest = manifest.replace("<application", '<application android:usesCleartextTraffic="true"', 1)

admob_meta = (
    '        <meta-data\n'
    '            android:name="com.google.android.gms.ads.APPLICATION_ID"\n'
    '            android:value="ca-app-pub-3940256099942544~3347511713"/>\n'
)
if "com.google.android.gms.ads.APPLICATION_ID" not in manifest:
    manifest = manifest.replace("</application>", admob_meta + "    </application>", 1)

with open(manifest_path, "w", encoding="utf-8") as f:
    f.write(manifest)

proguard_rules = """
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep @androidx.room.Entity class *
-dontwarn androidx.room.paging.**
-keep class androidx.work.** { *; }
-keep class com.google.android.gms.ads.** { *; }
"""
with open("android/app/proguard-rules.pro", "w", encoding="utf-8") as pf:
    pf.write(proguard_rules.strip() + "\n")

gradle_path = "android/app/build.gradle.kts"
with open(gradle_path, "r", encoding="utf-8") as f:
    gradle = f.read()

gradle = gradle.replace('applicationId = "com.lazaro.lzr_tv"', 'applicationId = "com.lazaro.lzrtv"')
gradle = gradle.replace("compileSdk = flutter.compileSdkVersion", "compileSdk = 36")
gradle = gradle.replace("targetSdk = flutter.targetSdkVersion", "targetSdk = 35")
gradle = gradle.replace("minSdk = flutter.minSdkVersion", "minSdk = 21")

lint_block = "\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n"
if "lint {" not in gradle:
    gradle = gradle.replace("android {", "android {" + lint_block, 1)

if 'getByName("release") {' in gradle:
    gradle = gradle.replace(
        'getByName("release") {',
        'getByName("release") {\n            isMinifyEnabled = false\n            isShrinkResources = false\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
        1,
    )

ks_b64 = os.environ.get("KEYSTORE_BASE64", "").strip()
if ks_b64:
    with open("android/app/upload-keystore.jks", "wb") as kf:
        kf.write(base64.b64decode(ks_b64))
    with open("android/key.properties", "w", encoding="utf-8") as pf:
        pf.write("storePassword=" + os.environ.get("STORE_PASSWORD", "") + "\n")
        pf.write("keyPassword=" + os.environ.get("KEY_PASSWORD", "") + "\n")
        pf.write("keyAlias=" + os.environ.get("KEY_ALIAS", "") + "\n")
        pf.write("storeFile=upload-keystore.jks\n")

    sign_cfg = (
        'val keystoreProperties = java.util.Properties()\n'
        'val keystorePropertiesFile = rootProject.file("key.properties")\n'
        'if (keystorePropertiesFile.exists()) {\n'
        '    keystoreProperties.load(java.io.FileInputStream(keystorePropertiesFile))\n'
        '}\n\n'
    )
    gradle = sign_cfg + gradle

    release_sign = (
        '    signingConfigs {\n'
        '        create("release") {\n'
        '            keyAlias = keystoreProperties.getProperty("keyAlias")\n'
        '            keyPassword = keystoreProperties.getProperty("keyPassword")\n'
        '            storeFile = file(keystoreProperties.getProperty("storeFile"))\n'
        '            storePassword = keystoreProperties.getProperty("storePassword")\n'
        '        }\n'
        '    }\n'
    )
    gradle = gradle.replace("buildTypes {", release_sign + "\n    buildTypes {", 1)
    gradle = gradle.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')

with open(gradle_path, "w", encoding="utf-8") as f:
    f.write(gradle)

web_index = "web/index.html"
with open(web_index, "r", encoding="utf-8") as f:
    html = f.read()
html = html.replace("<title>lzr_tv</title>", "<title>LZR TV</title>")
inject_web = '  <meta name="referrer" content="no-referrer">\n  <script src="https://jsdelivr.net"></script>\n'
if "hls.js" not in html:
    html = html.replace("</head>", inject_web + "</head>", 1)
with open(web_index, "w", encoding="utf-8") as f:
    f.write(html)
