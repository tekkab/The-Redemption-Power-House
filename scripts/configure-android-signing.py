#!/usr/bin/env python3
"""Configure the generated Capacitor Android project for a persistent release keystore."""
from pathlib import Path
import re

gradle = Path("android/app/build.gradle")
if not gradle.exists():
    raise SystemExit("Expected generated Gradle file android/app/build.gradle was not found.")

source = gradle.read_text()
if "signingConfigs {" in source and "signingConfig signingConfigs.release" in source:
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
if not re.search(r"\bbuildTypes\s*\{", source):
    raise SystemExit("Could not find the Android buildTypes block; refusing to modify the generated Gradle file.")
source = re.sub(r"(\bbuildTypes\s*\{)", signing + r"\1", source, count=1)
release_pattern = re.compile(r"(\brelease\s*\{)")
match = release_pattern.search(source)
if not match:
    raise SystemExit("Could not find the release build type; refusing to produce an unsigned release APK.")
insert_at = match.end()
source = source[:insert_at] + "\n            signingConfig signingConfigs.release" + source[insert_at:]
gradle.write_text(source)
print("Configured the release build to use the persistent GitHub Actions keystore.")
