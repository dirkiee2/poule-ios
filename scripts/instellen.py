#!/usr/bin/env python3
"""Zet vlak voor het bouwen de gegevens in de app die niet in de openbare code mogen staan.

Leest uit omgevingsvariabelen (in GitHub: geheimen):
  GOOGLE_SERVICE_INFO_PLIST  hele inhoud van GoogleService-Info.plist (Firebase, iOS-app)
  POULE_SPELERS              namen van de deelnemers, gescheiden door komma's
  POULE_CODE                 (optioneel) de uitnodigingscode; alleen de afdruk (sha256) komt in de app

Schrijft (alle drie in .gitignore of alleen op de bouwmachine):
  apple/Poule/GoogleService-Info.plist
  apple/Poule/Resources/PouleInstellingen.json   {"spelers": [...], "webadres": "...", "codeHash": "..."}
  apple/Poule/Info.plist                         + adresschema voor inloggen met Google (REVERSED_CLIENT_ID)

Druk nooit de inhoud af: de verslagen van deze openbare repository zijn voor iedereen te lezen.
"""
import hashlib
import json
import os
import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apple" / "Poule"


def fout(tekst: str) -> None:
    print(f"::error::{tekst}")
    sys.exit(1)


def main() -> None:
    plist_tekst = os.environ.get("GOOGLE_SERVICE_INFO_PLIST", "").strip()
    spelers_tekst = os.environ.get("POULE_SPELERS", "").strip()
    if not plist_tekst:
        fout("GitHub-geheim GOOGLE_SERVICE_INFO_PLIST ontbreekt.")
    if not spelers_tekst:
        fout("GitHub-geheim POULE_SPELERS ontbreekt.")

    try:
        firebase = plistlib.loads(plist_tekst.encode("utf-8"))
    except Exception:
        fout("GOOGLE_SERVICE_INFO_PLIST is geen geldig plist-bestand. Plak de hele inhoud van GoogleService-Info.plist.")
    for sleutel in ("GOOGLE_APP_ID", "PROJECT_ID", "API_KEY"):
        if not firebase.get(sleutel):
            fout(f"GOOGLE_SERVICE_INFO_PLIST mist {sleutel}. Download het bestand opnieuw in de Firebase-console.")
    if firebase.get("BUNDLE_ID") and firebase["BUNDLE_ID"] != "nl.tweededivisiepoule.app":
        fout("GOOGLE_SERVICE_INFO_PLIST hoort bij een andere bundel-ID dan nl.tweededivisiepoule.app.")

    spelers = [s.strip() for s in spelers_tekst.split(",") if s.strip()]
    if len(spelers) != len(set(spelers)):
        fout("POULE_SPELERS bevat een naam twee keer.")

    instellingen = {"spelers": spelers, "webadres": f"https://{firebase['PROJECT_ID']}.web.app"}
    code = os.environ.get("POULE_CODE", "").strip().lower()
    if code:
        instellingen["codeHash"] = hashlib.sha256(code.encode("utf-8")).hexdigest()

    (APP / "GoogleService-Info.plist").write_bytes(plistlib.dumps(firebase))
    (APP / "Resources" / "PouleInstellingen.json").write_text(
        json.dumps(instellingen, ensure_ascii=False), encoding="utf-8")

    reversed_id = firebase.get("REVERSED_CLIENT_ID")
    if reversed_id:
        info_pad = APP / "Info.plist"
        info = plistlib.loads(info_pad.read_bytes())
        types = [t for t in info.get("CFBundleURLTypes", []) if t.get("CFBundleURLName") != "google"]
        types.append({"CFBundleURLName": "google", "CFBundleURLSchemes": [reversed_id]})
        info["CFBundleURLTypes"] = types
        info_pad.write_bytes(plistlib.dumps(info))
        google = "aan"
    else:
        print("::warning::GoogleService-Info.plist heeft geen REVERSED_CLIENT_ID: inloggen met Google werkt niet. "
              "Zet Google aan bij Firebase → Authentication en download het bestand opnieuw.")
        google = "uit (geen REVERSED_CLIENT_ID)"

    print(f"Ingesteld: Firebase-project gevonden, {len(spelers)} deelnemers, "
          f"uitnodigingscode {'ingesteld' if code else 'niet ingesteld'}, inloggen met Google {google}.")


if __name__ == "__main__":
    main()
