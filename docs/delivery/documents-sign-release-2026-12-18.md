# Wave D release 1 — App 43 Documents and App 37 Sign (18 Dec 2026)

Owner approved the Wave D spec (18 Dec 2026) with the recommended choices. This is release D1.

## 43 Documents (`assets/documents-app.js`, panel `documents`)
- **Folders** open to all staff, to chosen departments (up to 4 per folder), or to the owner only. Only the owner makes or changes an owner-only folder; a documents manager (`documents.manage`) sees and manages every other folder. A folder can be closed to new files. The spec said "named roles"; access is set by **department**, which HQ already keeps.
- **Files** go to a new private storage bucket `hq-documents` (25 MB each, checked in the browser and by the server). Upload is two steps: HQ reserves a name (`f/<file>/<version>/<safe name>`), the phone uploads the file there (storage only accepts that exact name, from that person, within an hour, and never overwrites), then HQ checks the stored size and records the file's SHA-256 fingerprint.
- **Versions:** "New version" keeps every older version available to open. An uploaded file can never be swapped, even directly in the database.
- **Link** a file to a staff member, client, supplier or project (the server checks it exists). Title, note and folder can be changed by whoever added the file or a documents manager.
- **Opening** gives a 5-minute private link and is recorded. History (managers) shows uploads, new versions, openings, moves, bin, restore and removal, with who and when.
- **Bin:** whoever added a file (or a manager) can put it in the bin; a manager restores it. **Change from the spec:** after 30 days files are not removed automatically (HQ has no scheduled jobs). Instead Needs you tells documents managers "Empty the bin: N file(s) kept 30 days"; one tap removes them from storage. The document's record and history stay.
- A document that is out for signature, or signed, is **locked**: no new version, no bin.

## 37 Sign (`assets/documents-app.js` panel `sign`; the pad in `assets/sign-pad.js`, shared with the client portal)
- **Send to sign** (`sign.send`, and the owner): a document from Documents, a title, a message and 1–10 signers in order (active staff, the owner or clients). The first signer is notified and sees it in Needs you; each next signer is asked when the one before signs. The same document cannot be out twice.
- **Signing:** the signer opens the document (downloaded, its SHA-256 worked out on the phone and compared with the one sent; a different file is flagged), types their full name, draws a signature with a finger and ticks "I agree". The server refuses the signature unless the fingerprint matches the file that was sent and it is their turn. It records who, when, the account, the typed name, the drawn signature and the browser. A signature, once given, cannot be changed.
- **Not signing:** "I will not sign" with a reason closes the request and tells the sender. The sender or the owner can cancel with a reason. Either unlocks the document (unless it was signed before).
- **Contracts:** a request can be linked to an employment contract (needs Employees access) or a service contract (needs Service Contracts access) of one of the signers. When everyone has signed, that contract's "signed on" date is filled in. Service contracts get a new `signed_on` column for this (additive).
- **Signed record:** a printable page (print or save as PDF) with the document, its fingerprint, each signer's typed name, drawn signature and time, and "Check the file is unchanged", which downloads the stored file and compares fingerprints. **Note to the owner:** the spec said the signed copy is kept in Documents; the original file stays unchanged (protected by its fingerprint) and the signed record is produced from the stored signatures whenever it is opened, rather than as a second file.
- Every screen says this is a record of agreement kept in HQ, **not a certified electronic signature** from an outside provider.
- **Client portal:** a "Documents to sign" card on the overview (hidden when there is nothing) with "Open and sign" and "Record". Clients can open only the files they are asked to sign; they cannot open Documents.

## Keys and names
- New keys `documents.manage` (App 43) and `sign.send` (App 37). Contract links reuse `employees.manage` and `servicecontracts.manage`.
- Names use `dc` and `sg` (checked unused). Storage policies call three small checks (`dc_object_upload_ok`, `dc_object_read_ok`, `dc_object_delete_ok`); nothing else new is callable directly, and nothing is open to visitors who are not signed in.

## Tests
- `tests/db/documents_sign_test.sql` 99/99 on a private copy of live with a stand-in for Supabase storage (`tests/db/storage_standin.sql`, test copies only; live already has storage). It uploads, reads and deletes through the real storage rules as each person. It caught one gap before release: a manager emptying the bin could not remove the file, because storage only deletes files the person can see; fixed.
- 38 other DB suites unchanged on the copy with this release.
- `tests/ui/documents_sign_ui.py` 102/102 (owner phone + desktop; a staff member signing and declining; a changed file flagged; a client signing in the portal; the signed record and its check). All 18 browser suites pass (portal dialogs 32/32, one-row 104/104, menu 104/104); contract 272/272.
- Evidence: `docs/evidence/documents-sign/`.

## Live release (18 Dec 2026)
- `20261218192201_app43_37_documents_sign` applied with owner approval (the first approval request timed out unanswered; nothing was changed then). Before `93b3f278`; after `0c973b0c` = tested copy (708 functions, 195 triggers, rls_off 0, nothing new open to anon). Bucket `hq-documents` private, 25 MB; three storage rules added, all limited to that bucket; existing storage rules are each limited to their own bucket.
- Live read-only check as the owner: Documents opens (owner, manager, can send to sign; no folders yet; 4 departments to choose from), Sign opens (4 people can be asked to sign; contracts listed), Needs you works, Kitchen Display still opens, no files visible in the new storage.
