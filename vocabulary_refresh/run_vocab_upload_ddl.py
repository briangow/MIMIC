#!/usr/bin/env python3
import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Tuple

DDL_SCRIPT = 'etl/ddl/ddl_voc_5_4_2.sql'


def load_json(path: Path) -> dict:
    with path.open('r', encoding='utf-8') as f:
        return json.load(f)


def load_workflow_variables() -> Dict[str, str]:
    variables: Dict[str, str] = {}

    etlconf_path = os.environ.get('RUN_WORKFLOW_ETLCONF', '')
    if etlconf_path and Path(etlconf_path).is_file():
        etlconf = load_json(Path(etlconf_path))
        variables.update(etlconf.get('variables', {}))

    workflow_config_path = os.environ.get('RUN_WORKFLOW_CONFIG', '')
    if workflow_config_path and Path(workflow_config_path).is_file():
        workflow_conf = load_json(Path(workflow_config_path))
        variables.update(workflow_conf.get('variables', {}))

    return variables


def resolve_variables(value: str, variables: Dict[str, str]) -> str:
    resolved = value
    for key, replacement in variables.items():
        resolved = resolved.replace(key, replacement)
    return resolved


def resolve_setting(value: str, variables: Dict[str, str]) -> str:
    """Resolve a setting; return '' if it still holds an unresolved @placeholder."""
    resolved = resolve_variables(value, variables).strip()
    return '' if '@' in resolved else resolved


def get_vocab_targets(config: dict, variables: Dict[str, str]) -> List[Tuple[str, str, str]]:
    targets: List[Tuple[str, str, str]] = []
    seen = set()

    athena_project = resolve_setting(config.get('athena_project', ''), variables)
    athena_dataset = resolve_setting(config.get('athena_dataset', ''), variables)
    if athena_project and athena_dataset:
        key = (athena_project, athena_dataset)
        if key not in seen:
            seen.add(key)
            targets.append(('athena', athena_project, athena_dataset))

    for idx in range(1, 5):
        project = resolve_setting(config.get(f'custom_delta_project_{idx}', ''), variables)
        dataset = resolve_setting(config.get(f'custom_delta_dataset_{idx}', ''), variables)
        if project and dataset:
            key = (project, dataset)
            if key not in seen:
                seen.add(key)
                targets.append((f'custom_delta_{idx}', project, dataset))

    return targets


def existing_voc_tables(project: str, dataset: str) -> List[str]:
    """Return voc_* table names already present in project.dataset."""
    query = (
        f"SELECT table_name FROM `{project}.{dataset}`.INFORMATION_SCHEMA.TABLES "
        "WHERE STARTS_WITH(table_name, 'voc_') ORDER BY table_name"
    )
    result = subprocess.run(
        ['bq', 'query', '--use_legacy_sql=false', '--format=csv', '--quiet', query],
        capture_output=True, text=True, check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(
            f"Could not query {project}.{dataset}: {result.stderr.strip()}"
        )
    lines = [ln.strip() for ln in result.stdout.splitlines() if ln.strip()]
    return [ln for ln in lines[1:] if ln != 'table_name']


def main() -> int:
    parser = argparse.ArgumentParser(description='Create empty OMOP vocabulary tables in upload datasets.')
    parser.add_argument('--force', action='store_true', help='Recreate tables even if voc_* tables already exist (drops existing data).')
    args = parser.parse_args()

    workflow_config_path = os.environ.get('RUN_WORKFLOW_CONFIG', '')
    etlconf_path = os.environ.get('RUN_WORKFLOW_ETLCONF', '')

    if not workflow_config_path or not Path(workflow_config_path).is_file():
        print('Error: RUN_WORKFLOW_CONFIG is not set to a valid workflow config file.', file=sys.stderr)
        return 2

    if not etlconf_path or not Path(etlconf_path).is_file():
        print('Error: RUN_WORKFLOW_ETLCONF is not set to a valid etlconf file.', file=sys.stderr)
        return 2

    config = load_json(Path('vocabulary_refresh/vocabulary_refresh.conf'))
    variables = load_workflow_variables()
    variables.update(config.get('variables', {}))

    targets = get_vocab_targets(config, variables)
    if not targets:
        print('No vocabulary upload targets configured.')
        return 0

    for name, project, dataset in targets:
        try:
            existing = existing_voc_tables(project, dataset)
        except RuntimeError as exc:
            print(f'Error: {exc}', file=sys.stderr)
            return 1
        if existing and not args.force:
            print(f'Skipping {name}: {project}.{dataset} already has {len(existing)} voc_* tables '
                  f'(use --force to recreate and empty them).')
            continue
        if existing and args.force:
            print(f'--force: recreating {name}: {project}.{dataset}; existing data will be dropped.')
        print(f'Creating vocabulary tables for {name}: {project}.{dataset}')
        override = {
            'variables': {
                '@etl_project': project,
                '@etl_dataset': dataset,
            }
        }
        with tempfile.NamedTemporaryFile('w', suffix='.json', delete=False, encoding='utf-8') as tf:
            json.dump(override, tf)
            temp_config_path = tf.name

        try:
            cmd = [
                'python',
                'scripts/bq_run_script.py',
                '-e', etlconf_path,
                '-c', temp_config_path,
                DDL_SCRIPT,
            ]
            rc = subprocess.call(cmd)
            if rc != 0:
                return rc
        finally:
            Path(temp_config_path).unlink(missing_ok=True)

    return 0


if __name__ == '__main__':
    sys.exit(main())
