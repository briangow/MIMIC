#!/usr/bin/env python3
"""Generate and execute unified vocabulary materialized view DDL."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Sequence, Tuple


TABLES: Sequence[str] = (
    'voc_concept',
    'voc_concept_relationship',
    'voc_concept_ancestor',
    'voc_concept_synonym',
    'voc_drug_strength',
    'voc_vocabulary',
    'voc_concept_class',
    'voc_domain',
    'voc_relationship',
)


def load_json(path: Path) -> dict:
    with path.open('r', encoding='utf-8') as handle:
        return json.load(handle)


def load_workflow_variables() -> Dict[str, str]:
    variables: Dict[str, str] = {}
    for env_name in ('RUN_WORKFLOW_ETLCONF', 'RUN_WORKFLOW_CONFIG'):
        config_path = os.environ.get(env_name)
        if not config_path:
            continue
        path = Path(config_path)
        if not path.is_file():
            continue
        config = load_json(path)
        variables.update(config.get('variables', {}))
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


def get_sources(config: dict, variables: Dict[str, str]) -> List[Tuple[str, str, str]]:
    sources: List[Tuple[str, str, str]] = []

    athena_project = resolve_setting(config.get('athena_project', ''), variables).strip()
    athena_dataset = resolve_setting(config.get('athena_dataset', ''), variables).strip()
    if athena_project and athena_dataset:
        sources.append(('athena', athena_project, athena_dataset))

    for idx in range(1, 5):
        project = resolve_setting(config.get(f'custom_delta_project_{idx}', ''), variables).strip()
        dataset = resolve_setting(config.get(f'custom_delta_dataset_{idx}', ''), variables).strip()
        if project and dataset:
            sources.append((f'custom_delta_{idx}', project, dataset))

    deduped: List[Tuple[str, str, str]] = []
    seen = set()
    for name, project, dataset in sources:
        key = (project, dataset)
        if key in seen:
            continue
        seen.add(key)
        deduped.append((name, project, dataset))
    return deduped


def build_view_sql(view_project: str, view_dataset: str, sources: Sequence[Tuple[str, str, str]]) -> str:
    statements: List[str] = []
    for table in TABLES:
        union_sql = '\nUNION ALL\n'.join(
            f'SELECT * FROM `{project}.{dataset}.{table}`' for _, project, dataset in sources
        )
        statements.append(
            f'DROP MATERIALIZED VIEW IF EXISTS `{view_project}.{view_dataset}.{table}`;\n'
            f'CREATE MATERIALIZED VIEW `{view_project}.{view_dataset}.{table}` AS\n'
            f'{union_sql};'
        )
    return '\n\n'.join(statements) + '\n'


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    config_path = Path(__file__).resolve().with_name('vocabulary_refresh.conf')
    config = load_json(config_path)

    variables = load_workflow_variables()
    variables.update(config.get('variables', {}))

    view_project = resolve_variables(config.get('view_project', ''), variables).strip()
    view_dataset = resolve_variables(config.get('view_dataset', ''), variables).strip()
    if not view_project or not view_dataset:
        print('Error: vocabulary_refresh.conf must resolve view_project and view_dataset.', file=sys.stderr)
        return 2

    sources = get_sources(config, variables)
    if not sources:
        print('Error: no Athena or custom delta vocabulary datasets are configured.', file=sys.stderr)
        return 2

    etlconf = os.environ.get('RUN_WORKFLOW_ETLCONF')
    workflow_config = os.environ.get('RUN_WORKFLOW_CONFIG')
    if not etlconf or not workflow_config:
        print('Error: RUN_WORKFLOW_ETLCONF and RUN_WORKFLOW_CONFIG must be set.', file=sys.stderr)
        return 2

    sql = build_view_sql(view_project, view_dataset, sources)

    with tempfile.NamedTemporaryFile('w', suffix='.sql', delete=False, encoding='utf-8') as handle:
        handle.write(sql)
        temp_sql_path = Path(handle.name)

    try:
        cmd = [
            sys.executable,
            str(repo_root / 'scripts' / 'bq_run_script.py'),
            '-e',
            etlconf,
            '-c',
            workflow_config,
            str(temp_sql_path),
        ]
        return subprocess.call(cmd, cwd=repo_root)
    finally:
        try:
            temp_sql_path.unlink()
        except FileNotFoundError:
            pass


if __name__ == '__main__':
    raise SystemExit(main())
