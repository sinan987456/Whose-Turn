# Track B Draft Evaluation Set (Whose Turn AI Assistant)

- **Team:** T01 (Whose Turn / Sıra Kimde?)
- **Track:** Track B — Generative AI (Gemini Tool-Calling with 8 Tools + Multi-Turn Memory + 12-Document Mini-RAG)
- **Automated Test Suite:** `test/ai_chatbot_eval_test.dart`
- **Dataset Size:** 25 evaluation questions covering workload fairness, difficulty classification, next-assignee recommendation, teammate/project matching, member profile reports, weekly fair schedule planning, active task queue analysis, bias/spam detection, 24h fallback rule, security rules, and KVKK privacy.
- **Current Pass Rate (Deterministic Tool-Calling + RAG Engine):** **25 / 25 (100%)** (verified by `flutter test test/ai_chatbot_eval_test.dart`).

## Evaluation Questions & Expected Outcomes

| # | Question | Expected Tool | Expected Answer Criteria |
|---|---|---|---|
| 1 | Bu hafta en çok eforu kim harcadı? | `get_workload_summary` | Identifies `Emre` (`12 efor`) and reports group balance score |
| 2 | Ekipte en az yük kimde? | `get_workload_summary` | Identifies `Zeynep` (`3 efor`) as lowest workload |
| 3 | Grup denge skoru şu an kaç? | `get_workload_summary` | Reports `%` balance score and total effort (`22 efor`) |
| 4 | En yüksek performans puanı kimde? | `get_workload_summary` | Identifies `Emre` (`4.9★`) as highest-rated member |
| 5 | Performans yıldız sıralaması nasıl? | `get_workload_summary` | Lists rated members in descending rating order |
| 6 | Fırın temizliği sıradaki kime düşmeli? | `suggest_next_assignee` | Classifies as `4/5 efor` and recommends `Zeynep` |
| 7 | Çöpü çıkar görevi kaç efor? | `suggest_next_assignee` | Classifies as `1/5 efor` (Çok Kolay) |
| 8 | Veritabanı mimarisi görevi zor mu? | `suggest_next_assignee` | Classifies as `5/5 efor` (Çok Zor) |
| 9 | Banyo temizliği kim yapmalı? | `suggest_next_assignee` | Classifies as `4/5 efor` and suggests `Zeynep` |
| 10 | Market alışverişi kaç efor ve kime önerilir? | `suggest_next_assignee` | Classifies effort and recommends `Zeynep` |
| 11 | Flutter projesi için en uygun ekip arkadaşı kim? | `recommend_teammates_for_project` | Ranks `Emre` (`Flutter` + `4.9★`) #1 |
| 12 | Backend ve API projesi için kimi eklemeliyim? | `recommend_teammates_for_project` | Ranks `Sinan` (`Backend`, `API`) highest |
| 13 | Tasarım ve UI/UX için en uygun kişi kim? | `recommend_teammates_for_project` | Ranks `Zeynep` (`UI/UX`, `Tasarım`) highest |
| 14 | Şüpheli sürekli 5 yıldız spam puanı var mı? | `check_rating_bias` | Flags `Ali` (`3 kez sürekli 5★`) |
| 15 | 24 saat geçmesine rağmen puanlanmayan görev nasıl işlenir? | `check_rating_bias` | Mentions `24 saat` and `4★` default fallback rule |
| 16 | KVKK gizlilik kuralı nasıl çalışıyor? | `search_knowledge_and_history` | Mentions `KVKK`, `Member_1` anonymization, and `7 gün` photo cleanup |
| 17 | AI API çağrısında gerçek isimler gönderiliyor mu? | `search_knowledge_and_history` | Confirms real names/emails are NOT sent (anonymized) |
| 18 | 1-5 efor ölçeği nasıl belirlenir? | `search_knowledge_and_history` | Explains 1 (easy) to 5 (hard) difficulty weighting |
| 19 | Ev görevleri zorluk rehberi nedir? | `search_knowledge_and_history` | Retrieves kitchen/home chores effort guide |
| 20 | Proje ve yazılım görevleri zorluk rehberi nedir? | `search_knowledge_and_history` | Retrieves software/project effort guide |
| 21 | Emre'nin performans analizi nasıl? | `get_member_profile_report` | Reports `Emre`'s effort (`12`), rating (`4.9★`), and tags (`Tertemiz`) |
| 22 | Bu haftanın adil görev planını çıkar | `plan_weekly_schedule` | Distributes active tasks fairly and offers `balanceTurns` action |
| 23 | Aktif görev kuyruğunda dengesizlik var mı? | `analyze_task_queue` | Counts active/hard tasks (`2` active, `2` hard) |
| 24 | Firestore güvenlik kuralları verilerimi nasıl koruyor? | `search_knowledge_and_history` | Retrieves `personal_workspace` owner-only & member-scoped group rules |
| 25 | Kullanıcı ID ile ekibe kişi nasıl eklenir? | `search_knowledge_and_history` | Explains `WT-XXXXXX` User ID lookup & 6-digit invite codes |

## Planned Improvements for P3
1. **Semantic Embeddings & Hybrid Retrieval:** Replace keyword-scoring Mini-RAG with embedding-based retrieval so paraphrased Turkish/English queries match even without shared keywords.
2. **Live Gemini Multi-Turn Evaluation:** Run the 25-question eval set (expanded to 40+ questions) against live `gemini-2.5-flash` tool-calling and log latency, tool-selection accuracy, and hallucination rate.
3. **User Agreement Survey (>85% Target):** Add an in-app thumbs-up/down ("Bu öneri adil mi?") feedback collector to measure real student agreement against the P0 `>85%` target.
