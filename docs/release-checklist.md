# Release Checklist v1.0.0

## Two Weeks Before Release

- [ ] Privacy Policy published at `sheasy.app/legal/privacy`.
- [ ] Terms published at `sheasy.app/legal/terms`.
- [ ] Support page published at `sheasy.app/support`.
- [ ] Support email works.
- [ ] Release candidate checked by the team on real iOS and Android devices (R1-07 regression + Tural's manual checklist). No closed beta with external users (D-58).
- [ ] If the Google Play account is personal: the mandatory closed test (≥ 12 testers opted in for 14 days) has been running since ≥ 14 days before the launch date (Q-65).
- [ ] P0/P1 bugs closed.
- [ ] Backend staging is production-like.
- [ ] Web staging passes Lighthouse and SEO thresholds.
- [ ] Delete account flow works.

## One Week Before Release

- [ ] iOS build uploaded to TestFlight (technical channel for the team's release-candidate check, not a beta stage — D-58).
- [ ] Android AAB uploaded to Internal Track (same purpose).
- [ ] Store screenshots ready for AZ/RU/EN.
- [ ] Store descriptions reviewed for AZ/RU/EN.
- [ ] App Privacy Details completed.
- [ ] Google Play Data Safety completed.
- [ ] Content Rating completed.
- [ ] iOS Export Compliance completed.
- [ ] Production sitemap, robots, canonical, and hreflang checked.
- [ ] Payment webhook tested.

## Release Day

- [ ] Backend production deployed through manual approval.
- [ ] Web production deployed to `sheasy.app`.
- [ ] Sentry release created for backend, mobile, and web.
- [ ] FCM checked on production app.
- [ ] iOS and Android submitted for review on the same day; the first approved app is held (manual release) until both are approved — public release on both platforms together (D-58).
- [ ] Sitemap submitted to Google Search Console and Yandex Webmaster.

## After Approval

- [ ] Release notes published.
- [ ] Landing page store badges updated.
- [ ] Social launch posts published.
- [ ] Staged rollout enabled.
- [ ] Sentry monitored for 48 hours.
- [ ] Early reviews and crash reports triaged.

