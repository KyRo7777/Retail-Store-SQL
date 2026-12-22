#!/bin/bash
# Rebuilds everything from the three CSV files. Needs PostgreSQL 16 (psql on the path) and an empty database named retail:
#   createdb retail && ./run_all.sh
set -e
export PGOPTIONS="-c client_min_messages=warning"
cd "$(dirname "$0")"
psql -q -d retail -f 01_schema.sql
psql -q -d retail -f 02_clean.sql
psql -q -d retail -f 03_tests.sql  > results/03_tests_output.txt
psql -q -d retail -f 04_analysis.sql > results/04_analysis_output.txt
checks/export_results.sh
python3 checks/pandas_vs_sql.py | tee results/pandas_vs_sql_summary.txt   # needs pandas, scipy
python3 checks/make_charts.py                                             # needs matplotlib
