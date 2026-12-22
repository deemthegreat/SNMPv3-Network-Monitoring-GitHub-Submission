# Publication security review

The public address scheme is fictional. The source captures and backups are not redistributed. Actual address labels were removed from the Prometheus screenshots; metric names and results remain visible. Credential variables in the scripts are interactive prompts, never real values. No credentials or full running configuration are embedded.

Review checklist:
1. Compare the deliverables against locally known sensitive tokens without printing them.
2. Scan text for private addressing, credential literals, hash-like values, MAC/engine identifiers and private-key markers.
3. Inspect the screenshot pixels and OCR the final public images for identifying text.
4. Re-encode images without source metadata and inspect archive contents against an explicit allowlist.
5. Extract print PDF and DOCX text and inspect separately for sensitive literals; actual private IPv4 addresses are intentional in print only.
6. Check archive integrity, image count, relative-link targets and document rendering.

These checks reduce disclosure risk; they do not prove absolute security. Keep the print edition private. Rotate any credential that was displayed in the original session if not already rotated. The scripts are educational reproductions, not deployment-ready hardening templates.

## Verification results

| Check | Result |
|---|---|
| Exact candidate comparison | 56 locally derived sensitive/identity tokens checked; no matches after excluding the ordinary word "original" as a false positive. |
| Pattern scan | No detected literal credential fields, private-key blocks, MAC addresses or hash/engine-ID patterns. Public IPv4 scan found no actual lab addresses. |
| Screenshot inspection | 28 screenshots per edition; 56 image OCR results scanned. All 17 Prometheus evidence images with live addresses have targeted pixel removals, with conservative masks for uncertain rows. |
| Metadata and image integrity | 56 PNGs decoded and verified, with source EXIF, ICC, XMP and comment metadata absent. |
| Print extraction | 38-page PDF and DOCX XML scanned separately; actual private addressing intentionally retained in the print edition. |
| Reproducibility and layout | Five shell scripts passed shell syntax checks; generated dashboard parsed with 16 panels; Markdown relative links resolve. PDF pages rendered and inspected; no text boxes outside page bounds. |

The actual source logs and backups remain excluded. The report does not certify the live network or imply all potential exposures have been eliminated.
