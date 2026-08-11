# Sustained performance and thermal qualification

The app writes bounded JSONL telemetry to its Documents directory:
`ProjectMD-Qualification.jsonl`. Each completed Metal command buffer contributes
one sample containing CPU encode time, GPU timestamps when the device exposes
them, frame cadence, thermal state, resident-memory estimate, drawable size, and
command status.

Run the report tool against a copied device artifact:

```sh
Tools/QualificationReport.sh ProjectMD-Qualification.jsonl qualification.report.txt
```

The report is intentionally conservative. It rejects short runs, command
errors, critical thermal state, serious thermal state unless explicitly allowed,
CPU/cadence/memory budget violations, and missing GPU timestamps when
`QUAL_REQUIRE_GPU=1` is set. It reports unknown GPU values instead of treating
the simulator as a device GPU measurement.

Initial engineering defaults follow `docs/PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`:
CPU p95 is 15% of the target interval, GPU p95 is 70%, frame-interval p95 is
125% of the target interval, and memory slope is at most 1 MiB/minute. These
are qualification candidates, not a claim that a device tier has passed.

Example device run configuration:

```sh
QUAL_TARGET_FPS=60 \
QUAL_MIN_SAMPLES=36000 \
QUAL_MIN_SECONDS=600 \
QUAL_REQUIRE_GPU=1 \
Tools/QualificationReport.sh ProjectMD-Qualification.jsonl
```

Every recorder instance writes a `run_id`, scenario, device model, and OS
version into each row. The report rejects artifacts that mix run IDs unless
`QUAL_ALLOW_MULTIPLE_RUNS=1` is explicitly supplied. Set
`PROJECTMD_QUALIFICATION_SCENARIO` in the launch environment when a named
scenario is required.

The current simulator artifacts live under
`tests/artifacts/qualification/simulator-v3/` through
`tests/artifacts/qualification/simulator-v5/` and
`tests/artifacts/qualification/simulator-v28/` and
`tests/artifacts/qualification/simulator-v32/`. The current-source v32 run is
67.971 seconds with 4,079 valid post-warmup samples; CPU p95 is 1.640 ms, GPU
p95 is 0.276 ms, frame-interval p95 is 16.722 ms, memory slope is -12.262
MB/min, and thermal serious/critical rows are zero. It passes explicit interim
simulator budgets, but it is not a thermal or physical-device performance gate.
The default report thresholds remain intentionally tighter until the device
matrix ratifies the per-tier budgets.

The simulator is useful for lifecycle and rendering smoke tests, but its GPU
timing fields are commonly unknown and it cannot satisfy the physical thermal
gate. Physical runs must also record device model, OS build, battery/charging
state, brightness, ambient conditions, preset/scenario ID, and the matching
Instruments/Metal capture outside the app artifact.
