# M6A native Android evidence

Android 11 (API 30), emulator user 0, staging debug build from `e9d552c`. The images show test fixture data and were visually reviewed. The captures omit status bars and account details. The Beranda crop shows only the financial cards. The manifest retains one copy of the two byte-identical pre-push denial screens.

[M6A Android and hosted reconciliation report](../../../docs/M6A_ANDROID_HOSTED_VERIFICATION.md)

| Capture | Size | Observation |
| --- | --- | --- |
| [Before hosted denial](m6a-before-denial.png) | 480 × 742 | The locally authorized manual action is visible with 13 pending. |
| [Hosted denial](m6a-hosted-denial.png) | 480 × 742 | Server authorization is denied, and the 13 pending operations stay local. |
| [Persisted denial / authorized-run baseline](m6a-denial-after-cold-start.png) | 480 × 742 | The denial survives restart. The pre-push capture in the authorized run is byte-identical. |
| [Authorized push](m6a-authorized-push-outcome.png) | 480 × 742 | The UI reports 13 uploads, 13 acknowledged, and 0 pending. |
| [Authorized cold start](m6a-authorized-after-cold-start.png) | 480 × 742 | The same queue state is restored after force-stop and cold start. |
| [Empty-queue action](m6a-empty-outbox.png) | 480 × 742 | Sync Center reports no pending changes to upload. |
| [Reconciled Beranda](m6a-beranda-preserved.png) | 480 × 447 | The financial cards show the unchanged balance, wallets, income, and expense. |
| [Reconciled Anggaran](m6a-budget-makan-preserved.png) | 480 × 742 | Makan shows Rp175.000 used of Rp300.000, with Rp2.500 outside the budget. |

## SHA-256

```text
15c2c1e9e924769b89d95654eb859bb388fb6d96a66433d29a0c7508bf90598a  m6a-before-denial.png
8d29bfb72365071defa11c04fb984c57ec18f17a66671af1ffa2514fc0748586  m6a-hosted-denial.png
3206269a6333a90716addf3233626bd4fefbb355d7ba93650e713981269338b5  m6a-denial-after-cold-start.png
5bfcab8feca40e284363dc62abde87650992d85c9a2a7deac4d42dac9f3be292  m6a-authorized-push-outcome.png
31a34902fb0a6e2050ba04d5d8ae574f433509d51be9df15cf3120a493e4e8be  m6a-authorized-after-cold-start.png
5df04710c70ff8d58887e2fe369484b0993db0a4ec659acc0301dad58eb377fb  m6a-empty-outbox.png
58f89ee1008eb50acb9d2bc3689f6fe5116baffbcb2b97f53607b9ad17e3fff6  m6a-beranda-preserved.png
297e4e465126d4153f69e045562005754f42d1345ebbe70b0bd2bc1ae60e4de5  m6a-budget-makan-preserved.png
```
