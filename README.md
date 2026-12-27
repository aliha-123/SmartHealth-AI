# SmartHealth AI

**Offline-first health screening for rural Pakistan** - diabetes, blood pressure, anemia, jaundice and breathing - in **Urdu, English and Hindko**. One Flutter codebase for **Android, iPhone, tablets and the web**. Final Year Project, BS Computer Science.

> SmartHealth AI is a screening and health-education tool. It is not a medical device and does not diagnose disease.

---

## What it does

| Module | With a device | Without a device | AI model (trained on Asian data) |
|---|---|---|---|
| **Diabetes** | Bluetooth glucometer (GATT Glucose Profile 0x1808), meter-screen photo (OCR) | Typed reading, or questions only | XGBoost: 3-year risk (China, 211,812 adults) + "diabetes now" (Bangladesh, 5,373) |
| **Blood pressure** | Bluetooth BP cuff (GATT 0x1810), screen photo (OCR), 7-day home protocol | AI risk from age, sex, BMI, habits | XGBoost: high BP without a machine (China 211k) |
| **Anemia** | CBC lab report (typed or scanned) | Eyelid photo (beta) + symptom checklist | WHO 2024 cut-offs + CBC model (India + Bangladesh) + eyelid colour model (Ghana, beta) |
| **Jaundice** | - | Newborn skin photo on a white card + age, weight; adult liver signs | XGBoost on calibrated colour features (NeoJaundice, China, 2,235 photos) |
| **Breathing** | Pulse oximeter, digital stethoscope | Tap-to-count breaths, cough + breathing recording, TB questions | XGBoost on MFCC audio features (Coswara India; SPRSound China) |

Every result shows a **0-100 score**, **green / yellow / red triage**, a **confidence level** (higher with devices), the **top reasons** (tree-path attribution, the same numbers as xgboost `pred_contribs`) and plain-language advice. **Safety rules always override the AI** (for example sugar < 54 mg/dL, BP >= 180/110 with chest pain, SpO2 < 92 %, breathing >= 30/min, newborn yellow in the first 24 hours).

### Smartwatch (IoT)
Steps, heart rate, resting heart rate, sleep, SpO2 and (if recorded) BP and glucose from **Apple HealthKit** and **Android Health Connect** (`health` package). Used in the diabetes risk, the "right time to measure BP" prompt, the Reading Quality AI, the heart-rate recovery test and trends.

### Feature list (from the selection PDF)
* **Screening & devices**: A1-A8 (diabetes, BP + 7-day protocol, anemia, jaundice, breathing, smartwatch, works with or without devices, smart logbook OCR).
* **AI & accuracy**: risk score + confidence, explainable reasons, smart triage + safety rules, what-if simulator, combined heart risk, photo / audio quality gate, colour calibration card, multi-signal confidence, personal baseline, personal calibration, trigger finder + context tags, "if nothing changes" projection, IDRS baseline (South Asian validated), on-device privacy. Data donation is shown but disabled until ethics approval.
* **Trends & reports**: trends screen (plain sentence, normal band, 7/30/90 days, tap a day, gaps, one action), past vs current, estimated 3-month average (>= 14 readings, labelled rough), PDF report in English + Urdu/Hindko, anonymous QR referral card, closed-loop referral follow-up, doctor-visit helper, CBC lab-report explainer. The 48-hour doctor link needs a server (planned).
* **Daily use**: daily mission, offline reminders, prayer-time reminders (offline Karachi-method calculation), forgiving streaks + weekly score, 30-second check-in, walk-after-meal timer, voice diary, medicine helper (never changes doses), strip & supply tracker, check-up calendar, weekly insight + shareable card.
* **Food**: Pakistani meal plans (roti / katori / chamcha portions) for sugar, BP and anemia, budget mode, talk-to-log meals, Ramadan safe-to-fast check (IDF-DAR 2021 categories, simplified, always "ask your doctor").
* **Language & low literacy**: Urdu (RTL, Noto Nastaliq) + English + Hindko, read-aloud everywhere, offline chatbot "Sehat Saathi" with myth buster, danger-word SOS and no-dose rule, voice input, picture-based questions, guide character "Dr. Sehat".
* **Family & community**: family profiles, family / overseas guardians (SMS), care tasks, Lady Health Worker mode (households, follow-up list), anonymous village dashboard with outbreak signal, offline phone-to-phone sync file.
* **Safety**: SOS (1122 + SMS with location and last result), offline first-aid audio cards, emergency medical ID with QR, shake-to-SOS (while open), season alerts, free care finder, low-data / offline-first.
* **Unique ideas**: right-time BP check from the watch, **Reading Quality AI** (BP after walking, "fasting" after a meal, sugar spike -> wash hands), night cough counter (no audio stored), 30-second sit-to-stand (CDC STEADI norms), heart-rate recovery test, Urdu voice-note report, helper mode.

Future work (needs partners / approvals): teleconsult, SMS/keypad mode for basic phones, school screening, employer camps, automatic fall detection, data donation.

---

## Project structure

```
lib/
  core/ai/          tree_model.dart (offline XGBoost inference + attributions), engines.dart (clinical logic),
                    color_features.dart, audio_features.dart (same maths as the Python training code)
  core/data/        models + AppState (Hive, on-device only)
  core/devices/     Bluetooth GATT glucometer / BP cuff, HealthKit / Health Connect
  core/services/    notifications, TTS, SOS, prayer times, camera / OCR / audio
  core/l10n/        strings_en / strings_ur / strings_hnd (Hindko falls back to Urdu)
  core/theme/       design system (light + dark)
  features/         onboarding, home, screening flows, result, trends, care, food, chat, family,
                    community (LHW), emergency, reports, tests, more/settings
assets/models/      10 trained models (JSON) + validation reports
ml/                 Python training scripts (xgboost) and fixture generator
test/               parity tests (Dart == Python), clinical rule tests, parser and l10n tests
tool/configure_platforms.py   adds Android / iOS permissions, HealthKit entitlement, web title
```

## Run it

```bash
flutter create --platforms=android,ios,web --org pk.smarthealth --project-name smarthealth_ai .   # first time only
python3 tool/configure_platforms.py
flutter pub get
flutter test
flutter run            # phone or emulator
flutter run -d chrome  # web demo
```

GitHub Actions (`.github/workflows/build.yml`) runs the tests and builds an **Android APK**, an **unsigned iPhone build** and the **web demo on GitHub Pages** on every push to `main`. Installing on a real iPhone or publishing to the App Store needs an Apple Developer account (signing + HealthKit capability in Xcode).

## Retrain the models

```bash
pip install xgboost scikit-learn pandas pillow
python3 ml/train_tabular.py <datasets_dir> assets/models   # diabetes + hypertension
python3 ml/train_small.py   <datasets_dir> assets/models   # anemia + jaundice
python3 ml/train_audio.py   <datasets_dir> assets/models   # breathing (needs ffmpeg)
python3 ml/make_fixtures.py <datasets_dir> assets/models test/fixtures
```

## Model results (people the model never saw)

| Model | Data | Result |
|---|---|---|
| Diabetes 3-year risk | China 211k | AUC 0.92 internal; **0.84 external Japan**; 0.84 questions-only |
| Diabetes now | Bangladesh 5k | AUC 0.80 |
| High BP (no machine) | China 211k | AUC 0.79 internal; 0.79 external Japan |
| Anemia (CBC) | India + Bangladesh | AUC 0.99 (WHO rules) |
| Anemia eyelid photo (beta) | Ghana 497 | AUC 0.74 (5-fold) |
| Newborn bilirubin | NeoJaundice 2,235 | MAE 2.4 mg/dL, r = 0.79; treatment AUC 0.86 |
| Cough / breathing / lung sound | Coswara, SPRSound | AUC 0.67 / 0.65 / 0.75 |

Honest finding: diet questions alone could not predict child anemia (AUC 0.53), so the app uses a WHO checklist and advises a blood test instead.

## Datasets and licences
China health check-up cohort (Dryad, CC0) • Japan NAGALA (Dryad, CC0) • Bangladesh DiaHealth (Mendeley) • Lucknow and Dhaka CBC (Mendeley, CC BY 4.0) • Rural Qinghai children (Zenodo, CC0) • Ghana conjunctiva (Mendeley nt7r8hv2pz, CC BY 4.0) • NeoJaundice (Figshare) • SPRSound (CC BY 4.0) • Coswara (CC BY 4.0).

## Languages
English and Urdu are complete. Hindko covers all main screens; remaining texts fall back to Urdu. Hindko text should be reviewed by a native speaker before release.
