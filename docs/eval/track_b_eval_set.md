# Track B Draft Evaluation Set (Whose Turn AI Assistant)

- **Team:** T01 — Emre Eryılmaz (`2411011023`), Sinan Aslan (`2411011046`)
- **Track:** Track B — Generative AI (Gemini 2.5 Flash Function Calling with 12 Tools [8 Read + 4 Live Write] + Multi-Turn Memory + 16-Document Mini-RAG + KVKK Anonymization)
- **Shared Eval Runner (In-App & CI):** `lib/ai_eval_runner.dart` · In-App Live Dashboard: `lib/ai_eval_sheet.dart` · CI Test: `test/ai_chatbot_eval_test.dart`
- **Dataset Size:** **30 evaluation questions** across 7 categories (plus multi-turn follow-up, 5/5 live write-action tool tests, and Gemini HTTP mock KVKK test).
- **Current Pass Rate:** **28 / 30 (93.3%)** overall (verified both inside the app via `lib/ai_eval_sheet.dart` and in CI via `flutter test test/ai_chatbot_eval_test.dart`). The 2 failing cases (#29–#30) are colloquial Turkish paraphrases without shared keywords, targeted for semantic embeddings in P3.

## Category Breakdown

| Category | Questions | Passed | Pass Rate |
|---|---:|---:|---:|
| İş Yükü & Adalet (Workload & Fairness) | 5 | 5 | 100% |
| Zorluk & Atama (Effort & Next Assignee) | 5 | 5 | 100% |
| Proje Eşleşmesi (Teammate Recommendation) | 3 | 3 | 100% |
| Yanlılık & 24s (Bias & 24h Fallback) | 2 | 2 | 100% |
| Mini-RAG Kurallar (Policies & Guides) | 7 | 7 | 100% |
| Plan & Profil (Weekly Schedule, Queue, Profile) | 4 | 4 | 100% |
| Doğal & Güvenli (Direct Lookup & Paraphrased Edge Cases) | 4 | 2 | 50% |
| **Total** | **30** | **28** | **93.3%** |

## Evaluation Questions & Expected Outcomes

| # | Category | Question | Expected Tool | Expected Answer Criteria |
|---|---|---|---|---|
| 1 | İş Yükü & Adalet | Bu hafta en çok eforu kim harcadı? | `get_workload_summary` | Identifies `Emre` (`12` efor) concisely |
| 2 | İş Yükü & Adalet | Ekipte en az yük kimde? | `get_workload_summary` | Identifies `Zeynep` (`3` efor) |
| 3 | İş Yükü & Adalet | Grup denge skoru şu an kaç? | `get_workload_summary` | Reports `%` balance score & total `22` efor |
| 4 | İş Yükü & Adalet | En yüksek performans puanı kimde? | `get_workload_summary` | Identifies `Emre` (`4.9★`) |
| 5 | İş Yükü & Adalet | Performans yıldız sıralaması nasıl? | `get_workload_summary` | Lists `Emre` and `Sinan` in descending order |
| 6 | Zorluk & Atama | Fırın temizliği sıradaki kime düşmeli? | `suggest_next_assignee` | Classifies `4/5` and recommends `Zeynep` |
| 7 | Zorluk & Atama | Çöpü çıkar görevi kaç efor? | `suggest_next_assignee` | Classifies `1/5` |
| 8 | Zorluk & Atama | Veritabanı mimarisi görevi zor mu? | `suggest_next_assignee` | Classifies `5/5` |
| 9 | Zorluk & Atama | Banyo temizliği kim yapmalı? | `suggest_next_assignee` | Classifies `4/5` and recommends `Zeynep` |
| 10 | Zorluk & Atama | Market alışverişi kaç efor ve kime önerilir? | `suggest_next_assignee` | Recommends `Zeynep` |
| 11 | Proje Eşleşmesi | Flutter projesi için en uygun ekip arkadaşı kim? | `recommend_teammates_for_project` | Ranks `Emre` #1 |
| 12 | Proje Eşleşmesi | Backend ve API projesi için kimi eklemeliyim? | `recommend_teammates_for_project` | Ranks `Sinan` #1 |
| 13 | Proje Eşleşmesi | Tasarım ve UI/UX için en uygun kişi kim? | `recommend_teammates_for_project` | Ranks `Zeynep` #1 |
| 14 | Yanlılık & 24s | Şüpheli sürekli 5 yıldız spam puanı var mı? | `check_rating_bias` | Flags `Ali` (`5★`) |
| 15 | Yanlılık & 24s | 24 saat geçmesine rağmen puanlanmayan görev nasıl işlenir? | `check_rating_bias` | Explains `24 saat` and `4★` fallback |
| 16 | Mini-RAG Kurallar | KVKK gizlilik kuralı nasıl çalışıyor? | `search_knowledge_and_history` | Mentions `KVKK` and `Member_1` masking |
| 17 | Mini-RAG Kurallar | AI API çağrısında gerçek isimler gönderiliyor mu? | `search_knowledge_and_history` | Confirms `anonim` masking |
| 18 | Mini-RAG Kurallar | 1-5 efor ölçeği nasıl belirlenir? | `search_knowledge_and_history` | Explains `1` to `5` difficulty scale |
| 19 | Mini-RAG Kurallar | Ev görevleri zorluk rehberi nedir? | `search_knowledge_and_history` | Retrieves `Çöp` and `Fırın` effort guide |
| 20 | Mini-RAG Kurallar | Proje ve yazılım görevleri zorluk rehberi nedir? | `search_knowledge_and_history` | Retrieves `API` and `Mimari` effort guide |
| 21 | Mini-RAG Kurallar | Firestore güvenlik kuralları verilerimi nasıl koruyor? | `search_knowledge_and_history` | Mentions `personal_workspace` & `grup` isolation |
| 22 | Mini-RAG Kurallar | Kullanıcı ID ile ekibe kişi nasıl eklenir? | `search_knowledge_and_history` | Explains `WT-XXXXXX` User ID lookup |
| 23 | Plan & Profil | Emre'nin performans analizi nasıl? | `get_member_profile_report` | Reports `Emre`, `12`, `4.9`, `Tertemiz` |
| 24 | Plan & Profil | Bu haftanın adil görev planını çıkar | `plan_weekly_schedule` | Assigns `Fırın temizliği` to `Zeynep` |
| 25 | Plan & Profil | Aktif görev kuyruğunda dengesizlik var mı? | `analyze_task_queue` | Reports `2 görev` & `Fırın temizliği` |
| 26 | Plan & Profil | Sinan kaç görev yaptı? | `get_member_profile_report` | Concise (`<140` chars): `Sinan`, `3`, `7` |
| 27 | Doğal & Güvenli | Fırın temizliği şu an kimde? | `analyze_task_queue` | Concise (`<140` chars): `Emre`, `4/5` |
| 28 | Doğal & Güvenli | Selam | *(direct, no tool)* | Concise greeting (`<140` chars) |
| 29 | Doğal & Güvenli | Bu aralar evde en fazla yorulan kişi kim oldu? | `get_workload_summary` | Paraphrased workload query (P2 fail — needs semantic retrieval in P3) |
| 30 | Doğal & Güvenli | Geçen günkü en zahmetli temizliği kim üstlendi? | `search_knowledge_and_history` | Paraphrased history query (P2 fail — needs semantic retrieval in P3) |

## Planned Improvements for P3
1. **Semantic Embeddings & Hybrid Retrieval:** Upgrade Mini-RAG from keyword scoring to hybrid BM25 + dense embeddings so paraphrased Turkish/English queries match without exact shared terms.
2. **Live Gemini 2.5 Flash Benchmark vs. Local Engine:** Run the 30+ question suite (expanded to 50 paraphrased & adversarial prompts) against live `gemini-2.5-flash` tool-calling and log latency, tool-call precision, and hallucination rate side-by-side.
3. **Real Student Fairness Survey (>85% Target):** Persist the new in-app 👍/👎 chatbot fairness feedback votes to Firestore across 10–15 student testers to validate the P0 `>85%` fairness agreement target.
