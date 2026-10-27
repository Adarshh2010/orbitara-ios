#!/usr/bin/env python3
"""Check the iOS checkout catalogue against the live shared backend and Android catalogue."""
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]
backend = (root.parent / "Astrology 2/backend/functions/src/pricing.js").read_text()
android = (root.parent / "Astrology 2/app/src/main/java/com/orbitara/astrology/data/CreditCatalog.kt").read_text()
swift = (root / "Orbitara/Premium/QuestionPack.swift").read_text()

server_packs = {product: int(count) for product, count in re.findall(
    r"\{ productId: '(orbitara_questions_[^']+)', legacyProductId: '[^']+', questions: (\d+)", backend)}
android_packs = {product: (int(amount) + int(bonus)) // 30 for product, amount, bonus in re.findall(
    r'CreditPack\(productId = "([^"]+)", amount = (\d+), bonus = (\d+)', android)}
ids = dict(re.findall(r'case (\w+) = "([^"]+)"', swift))
ios_packs = {ids[name]: int(count) for name, count in re.findall(r'case \.(\w+): (\d+)', swift)}
assert len(server_packs) == 4, "The backend pack catalogue changed; review this check."
assert server_packs == android_packs == ios_packs, (server_packs, android_packs, ios_packs)
print("Store catalogue parity passed: all four product IDs and question quantities match the backend and Android.")

constants = (root.parent / "Astrology 2/backend/functions/src/constants.js").read_text()
subscriptions = (root.parent / "Astrology 2/app/src/main/java/com/orbitara/astrology/data/SubscriptionManager.kt").read_text()
products = (root / "Orbitara/Premium/OneTimeProduct.swift").read_text()
one_time = re.findall(r'case \w+ = "([^"]+)"', products)
assert len(one_time) == 4
for product in one_time:
    assert "'" + product + "'" in constants, product
    assert '"' + product + '"' in subscriptions, product
print("One-time product parity passed: compatibility, partner change, natal and 2027 match Android and the backend.")
