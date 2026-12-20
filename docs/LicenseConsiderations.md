# License Considerations

**Decision (D32, 2026-12-19):** Alembra, including the client and the Knowledge Cloud backend, is **source-available under the Business Source License 1.1 (BSL 1.1)**, with an Additional Use Grant. This supersedes the earlier Apache License 2.0 decision (A1). The license text is in [LICENSE.md](../LICENSE.md).

## What the license allows

The Additional Use Grant permits free production use of Alembra, including:

* **Individuals and organizations** deploying it internally.
* **Hosting and commercially monetizing Alembra Knowledge Clouds** for third parties.

It does **not** permit using Alembra, or anything derived from it, to build, offer, or distribute a **commercial competing user interface or white-labeled client application**. Those uses, and any commercial patent license, need a separate written **Commercial License** from the Licensor (`licensing@alembra.org`).

Every feature remains available to every user at no cost; there are no license keys and no paid tier of the software.

## Why BSL 1.1

* **Protects the product while staying free to use.** Anyone can read, run, and modify the code, and companies and Knowledge Cloud hosts can use it in production, but a competitor cannot repackage Alembra's client as their own commercial product.
* **Becomes fully open later.** On the **Change Date**, each version converts to the **Change License**. Both are still to be chosen with an IP attorney (see the placeholders in [LICENSE.md](../LICENSE.md)).
* **Works with patents.** Certain methods are intended to be patented; the license grants no patent license for a commercial competing user interface outside a Commercial License.

## Trademarks

The license covers copyright, not trademarks. The **Alembra** name and logo are reserved by the project; what others may do with them without asking is in [BrandGuidelines.md](BrandGuidelines.md#9-trademark-use).

## Brand assets

The logo files in `assets/branding/` are covered by BSL 1.1 like the rest of the repository, with trademark rights reserved. Their wordmark is set in Inter (SIL Open Font License 1.1) and converted to outlines; the font itself is not distributed, so no OFL notice is required.

## NOTICE file

[NOTICE.md](../NOTICE.md) records the copyright and original authorship:

```markdown
Alembra
Copyright 2026 Steven D. Stamps

This product includes software originally created and architected by
Steven D. Stamps (https://alembra.org).
```

## Still to decide

* **Change Date and Change License:** for example, four years after each release, converting to the Apache License 2.0 or the GNU AGPL v3.0.
* **Official license text:** the unmodified BSL 1.1 terms must still be appended to [LICENSE.md](../LICENSE.md).
* **Earlier Apache 2.0 versions:** versions published before 2026-12-19 were released under Apache 2.0, and anyone who obtained them keeps those rights for those versions.
* **Contributions:** the Licensor needs the right to offer contributors' code under a Commercial License too. Is a Contributor License Agreement (CLA) or a Developer Certificate of Origin required (Q40 in [OutstandingQuestions.md](OutstandingQuestions.md#q40-contributions-under-bsl-11))?
* **Paid hosting:** an Alembra-hosted Knowledge Cloud may be a paid service (Q31); the license permits commercially hosted Knowledge Clouds.
