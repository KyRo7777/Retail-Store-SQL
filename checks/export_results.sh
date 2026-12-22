#!/bin/bash
# Exports every analysis view (q01..q26), the test view and the list of guide checks to results/*.csv
cd "$(dirname "$0")/.." && mkdir -p results
for v in $(psql -d retail -At -c "select table_name from information_schema.views where table_schema='public' and (table_name ~ '^q[0-9]' or table_name='v_test_results') order by 1"); do
  psql -d retail --csv -c "select * from $v" > "results/$v.csv"
done
echo "exported $(ls results/*.csv | wc -l) result files to results/"
