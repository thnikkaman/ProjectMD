# Conformance fixture provenance

The reference implementation is the vendored `libprojectM-4.1.7` tree under
`vendor/projectm/libprojectM-4.1.7`. The corpus is the union of:

- `Resources/Presets/**/*.milk` — the app-bundled review corpus.
- `vendor/projectm/libprojectM-4.1.7/presets/**/*.milk` — upstream parser and
  renderer fixtures.

Regenerate the deterministic inventory with:

```sh
./Tools/CorpusConformance.sh
```

The generated `tests/artifacts/conformance/latest/` directory records the
sorted file manifest, feature counts, and SHA-256 hashes. Runtime golden
frames must record the exact projectM commit, compiler, device, pixel format,
drawable size, audio fixture, seed, and frame number alongside every output.

No generated artifact may be treated as a golden reference merely because it
was produced by ProjectMD. Reference outputs must come from the pinned
projectM implementation or a reviewed mathematical oracle.
