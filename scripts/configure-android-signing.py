#!/usr/bin/env python3
"""Configure the generated Capacitor Android project for a persistent release keystore."""
from pathlib import Path
import re

gradle = Path("android/app/build.gradle")
if not gradle.exists():
    raise SystemExit("Expected generated Gradle file android/app/build.gradle was not found.")

source = gradle.read_text()
if "signingConfig signingConfigs.release" in source:
    print("Release signing is already configured.")
    raise SystemExit(0)

signing = """
    signingConfigs {
        release {
            storeFile file(System.getenv("ANDROID_KEYSTORE_PATH"))
            storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias System.getenv("ANDROID_KEY_ALIAS")
            keyPassword System.getenv("ANDROID_KEY_PASSWORD")
        }
    }

"""
build_types = re.search(r"\bbuildTypes\s*\{", source)
if not build_types:
    raise SystemExit("Could not find the Android buildTypes block; refusing to modify the generated Gradle file.")
source = source[:build_types.start()] + signing + source[build_types.start():]

release = re.search(r"\bbuildTypes\s*\{\s*release\s*\{", source)
if not release:
    raise SystemExit("Could not find the release build type; refusing to produce an unsigned release APK.")
insert_at = release.end()
source = source[:insert_at] + "\n            signingConfig signingConfigs.release" + source[insert_at:]
gradle.write_text(source)
print("Configured the release build to use the persistent GitHub Actions keystore.")
