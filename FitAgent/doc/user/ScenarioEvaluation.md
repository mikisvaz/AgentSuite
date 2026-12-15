# Separate execution, evaluation and continuation

A use-case directory contains `main.chat` and the files the working agent needs. Keep evaluation instructions outside that directory, for example:

```text
suite/
  initial/main.chat
  initial.analyze.chat
  continuation/main.chat
  continuation.analyze.chat
```

Root-level `analyze.chat` and `analysis.chat` are reserved and rejected in a use-case directory. Move existing rubrics next to the scenario, and pass their path explicitly to `analyze` or `bundle`. The evaluation is not staged in the worker sandbox, nor is it an input of `use_case`. Do not put rubrics in the target repository or agent-readable fixtures. Blindness additionally requires operator-side filesystem/sandbox grants that do not expose the external evaluator directory.

```bash
scout workflow task FitAgent analyze --use_case suite/initial \
  --endpoint MODEL --endpoint_analyst REVIEW_MODEL \
  --evaluation suite/initial.analyze.chat --jobname trial-1
```

`instructions` takes precedence over `evaluation`, then the built-in default. `endpoint_analyst` selects the evaluator only. The evaluation is an explicit typed file input, not a file discovered after the analysis job was constructed.

## Analyze an exact existing execution

Use the existing native dependency override (do not pass a previous job result as `--use_case`). `RUN` is the actual completed `use_case` job result path, not its `.files` directory. Run in the normal Scout context where this job resolves.

```bash
scout workflow task FitAgent analyze --override_deps "FitAgent#use_case=$RUN" \
  --evaluation suite/initial.analyze.chat --endpoint_analyst REVIEW_MODEL \
  --jobname trial-1-review-v2
```

Use a new analyst job name or changed evaluation content to obtain a distinct analysis. The work dependency stays the existing completed Step. Use `--printpath` on a normal task invocation to obtain its result path; this option executes the job if needed, it is not a dry run. The Ruby API is `FitAgent.job(:analyze, name, {'FitAgent#use_case'=>Step.load(run_path), evaluation: evaluation_file})`.

To export a specific run without inference, use `bundle --skip_analysis true --override_deps "FitAgent#use_case=$RUN"` (check the installed boolean CLI spelling). To export an already completed analysis too, supply both `FitAgent#use_case=$RUN` and `FitAgent#analyze=$ANALYSIS` through the native override input, separated as documented by Scout CLI; their run dependencies must match. Bundles are compact review exports, not full project snapshots. Do not use them as continuation repositories.

## Continue a project

Read `info[:sandbox]` from the exact previous completed job. Pass that directory to `--repo` in copy mode and supply the new use-case directory (often only `main.chat`). Keep native jobs, dossier state and other scientific outputs. The new main chat replaces the earlier chat, and `main.chat.files` is excluded by the repository copy. Other nested logs may still exist: if evaluating notebook-only continuity, explicitly restrict access to prior transcripts. Use a distinct job name for each measured execution.

Logical Scout paths such as `var/jobs/...` should resolve in the current project. Preserve those paths and use `Path` resolution at consumption; do not make a located checkout root part of scientific result identity. Run a small relocation test before large campaigns. The original sandbox is preserved by `repo_mode copy`; do not use `link` for independent experiments.

The general `Path` directory digest is not a complete recursive snapshot fingerprint. For controlled repetitions, use distinct job names or explicit source revisions/fingerprints. This change does not replace Scout's general digest machinery.
