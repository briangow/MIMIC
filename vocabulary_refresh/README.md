# Vocabulary refresh

This folder loads OMOP vocabularies into BigQuery. It has three parts:

- **Upload datasets:** one per source (Athena and each custom delta). Each holds raw vocabulary tables.
- **Unified view dataset** (`@voc_project.@voc_dataset`): holds the `voc_*` materialized views that union every configured source dataset.
- **Config:** `vocabulary_refresh/vocabulary_refresh.conf` maps the source folders and datasets. Its values come from `conf/<env>.etlconf`.

## One-time setup

1. Create these BigQuery datasets manually. The scripts do not create datasets.
   - The unified view dataset, `@voc_project.@voc_dataset`.
   - The Athena upload dataset, `@athena_project.@athena_dataset`, if you use Athena.
   - One dataset per custom delta, `@custom_delta_project_N.@custom_delta_dataset_N`.
2. Set the source variables in `conf/<env>.etlconf`:
   - `athena_vocab_dir`, `athena_project`, `athena_dataset`
   - `custom_delta_vocab_dir_N`, `custom_delta_project_N`, `custom_delta_dataset_N`
3. Create the unified view DDL:
   ```
   python scripts/run_workflow.py -e conf/<env>.etlconf -c conf/workflow_ddl.conf
   ```
4. Create the empty vocabulary tables in each upload dataset:
   ```
   python scripts/run_workflow.py -e conf/<env>.etlconf -c conf/workflow_vocab_upload_ddl.conf
   ```
   This step checks each upload dataset (Athena and each custom delta). If a dataset already has `voc_*` tables, it is skipped so loaded data is not dropped. Empty datasets get the empty table DDL. To empty and recreate populated datasets, run `python vocabulary_refresh/run_vocab_upload_ddl.py --force`. `--force` drops existing data in every upload dataset.

## Upload and rebuild views

Run:

```
python scripts/run_workflow.py -e conf/<env>.etlconf -c conf/workflow_vocabulary_refresh.conf
```

This runs two steps:

1. `vocabulary_refresh/upload_vocab_to_bq.py --replace` loads each source whose `*_vocab_dir` is set.
2. `vocabulary_refresh/create_vocab_views.py` rebuilds the `voc_*` views over every source whose project and dataset are set.

### Loading only some sources

To keep an existing upload, leave its `*_vocab_dir` empty in `conf/<env>.etlconf`. The uploader skips that source and does not change its tables.

The view step still includes that source's dataset as long as its `*_project` and `*_dataset` are set. So to rebuild views after adding a new custom delta, keep every project and dataset set, and set `*_vocab_dir` only for the sources you want to load.

## Notes

- The uploader loads tables into existing datasets only. It does not create them.
- Athena is optional. Leave `athena_vocab_dir` empty to skip it.
- The view step drops and recreates each `voc_*` view.
- Changing `vocabulary_refresh.conf` changes which sources are loaded and unioned. Keep it consistent with `conf/<env>.etlconf`.
