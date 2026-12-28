# Sherlock on TRMNL

A [TRMNL](https://trmnl.com) plugin that shows your trackers on an e-ink display. It reads
`/users/trmnl` on your Sherlock with a token from Settings → Developer, and works with the hosted
version and your own server, as long as TRMNL can reach it from the internet.

Needs [trmnlp](https://github.com/usetrmnl/trmnlp), Firefox and ImageMagick.

```sh
trmnlp lint
trmnlp test --report report   # draws every screen with tests/stats.json
SHERLOCK_URL=http://localhost:3000 SHERLOCK_TOKEN=... trmnlp serve
```

The token `demo` answers with made-up stats, dated up to today. The published plugin uses it, because TRMNL
draws the public preview from the author's settings. To see your own trackers, install the plugin again.

`trmnlp push` rewrites `src/settings.yml` without `polling_headers`. Restore the file before you push again.

Installed plugins update by themselves while a self-hosted Sherlock may be older, so the plugin has to
work without fields that were added later.
