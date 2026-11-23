#!/usr/bin/env python3
"""Inspect built bundle resources without launching the app or certifying App Store privacy labels."""
import pathlib
import plistlib
import re
import sys

ALLOWED_ROOT = {"NSPrivacyTracking", "NSPrivacyTrackingDomains", "NSPrivacyCollectedDataTypes", "NSPrivacyAccessedAPITypes"}
API_TYPES = {"NSPrivacyAccessedAPICategory" + value for value in
             ("UserDefaults", "SystemBootTime", "FileTimestamp", "DiskSpace", "ActiveKeyboards")}
PURPOSES = {"NSPrivacyCollectedDataTypePurpose" + value for value in
            ("AppFunctionality", "Analytics", "ProductPersonalization", "DeveloperAdvertising", "ThirdPartyAdvertising", "Other")}
DATA_TYPES = {"NSPrivacyCollectedDataType" + value for value in (
    "Name", "EmailAddress", "PhoneNumber", "PhysicalAddress", "OtherUserContactInfo",
    "Health", "Fitness", "PaymentInfo", "CreditInfo", "OtherFinancialInfo",
    "PreciseLocation", "CoarseLocation", "SensitiveInfo", "Contacts", "EmailsOrTextMessages",
    "PhotosorVideos", "AudioData", "GameplayContent", "CustomerSupport", "OtherUserContent",
    "BrowsingHistory", "SearchHistory", "UserID", "DeviceID", "PurchaseHistory",
    "ProductInteraction", "AdvertisingData", "OtherUsageData", "CrashData", "PerformanceData",
    "OtherDiagnosticData", "EnvironmentScanning", "Hands", "Head", "OtherDataTypes",
)}


def manifest(file):
    value = plistlib.loads(file.read_bytes())
    assert isinstance(value, dict) and set(value).issubset(ALLOWED_ROOT), f"Unexpected manifest root: {file.name}"
    if "NSPrivacyTracking" in value:
        assert type(value["NSPrivacyTracking"]) is bool
    domains = value.get("NSPrivacyTrackingDomains", [])
    assert isinstance(domains, list) and all(isinstance(item, str) and item for item in domains)
    assert not domains or value.get("NSPrivacyTracking") is True
    apis = value.get("NSPrivacyAccessedAPITypes", [])
    assert isinstance(apis, list)
    for api in apis:
        assert set(api) == {"NSPrivacyAccessedAPIType", "NSPrivacyAccessedAPITypeReasons"}
        assert api["NSPrivacyAccessedAPIType"] in API_TYPES
        reasons = api["NSPrivacyAccessedAPITypeReasons"]
        assert isinstance(reasons, list) and reasons and all(isinstance(reason, str) and re.fullmatch(r"[0-9A-F]{4}\.\d+", reason) for reason in reasons)
    collection = value.get("NSPrivacyCollectedDataTypes", [])
    assert isinstance(collection, list)
    declared_types = set()
    for entry in collection:
        assert set(entry) == {"NSPrivacyCollectedDataType", "NSPrivacyCollectedDataTypeLinked", "NSPrivacyCollectedDataTypeTracking", "NSPrivacyCollectedDataTypePurposes"}
        kind = entry["NSPrivacyCollectedDataType"]
        assert kind in DATA_TYPES, f"Unknown collected data type in {file.name}: {kind}"
        assert kind not in declared_types, f"Duplicate collected data type in {file.name}: {kind}"
        declared_types.add(kind)
        assert type(entry["NSPrivacyCollectedDataTypeLinked"]) is bool and type(entry["NSPrivacyCollectedDataTypeTracking"]) is bool
        assert not entry["NSPrivacyCollectedDataTypeTracking"] or value.get("NSPrivacyTracking") is True
        purposes = entry["NSPrivacyCollectedDataTypePurposes"]
        assert isinstance(purposes, list) and purposes and set(purposes).issubset(PURPOSES)
        assert len(purposes) == len(set(purposes))
    return value


app = pathlib.Path(sys.argv[1]).resolve()
repo = pathlib.Path(__file__).resolve().parents[1]
for bundle, source in [(app, repo / "Orbitara/PrivacyInfo.xcprivacy"),
                       (app / "PlugIns/OrbitaraWidgetsExtension.appex", repo / "OrbitaraWidgets/PrivacyInfo.xcprivacy")]:
    assert manifest(bundle / "PrivacyInfo.xcprivacy") == manifest(source), f"Missing/stale privacy resource in {bundle.name}"
files = list(app.rglob("PrivacyInfo.xcprivacy"))
for file in files:
    manifest(file)
print(f"Built app/widget privacy resources match source; {len(files)} bundled manifests pass local structure checks. Collection completeness and Apple validation remain separate.")
