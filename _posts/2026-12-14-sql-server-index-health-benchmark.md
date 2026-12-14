---
layout: post
title: "How much do missing, unused, and fragmented indexes cost in SQL Server?"
description: "12 A/B tests on SQL Server 2025: What missing, unused, and duplicate indexes, fragmentation, stale statistics, and maintenance strategies cost in time, reads, and log."
tags:
  - sqlserver
  - database
  - performance
  - sql
---

In 12 A/B tests on SQL Server 2025, a missing index made a selective query 456 times slower, ten unused indexes cut INSERT throughput by 94%, and an index at 0% fragmentation and 50% page density made a full scan 37% slower. These numbers come from the <a href="https://www.devart.com/white-papers-landing/sql-server-index-health-benchmark-report-2027.pdf" target="_blank" rel="noopener">SQL Server Index Health Benchmark Report 2027</a> by Devart dbForge. The report publishes the scripts so you can rerun the cases on your own PC.

## Key takeaways

- Missing indexes cost the most: selective and top-N queries ran 35 to 710 times slower without a supporting index.
- Unused indexes slow down writes: ten of them made a 100,000-row INSERT 16.8 times longer.
- Fragmentation is only part of index health: page density explained the warm-cache and full-scan slowdowns.
- REORGANIZE does not update statistics: a stale estimate kept a plan 7.8 times slower until a 2-second statistics update.
- Threshold-based maintenance is cheaper: it matched a nightly full rebuild at 34% of its maintenance time.

## How the benchmark was run

Each of the 12 cases is an A/B test: the same query or operation runs against two states of the same database, with indexing as the controlled difference. The report ran them on SQL Server 2025 Developer Edition with deterministic data in tables of 2 to 6 million rows, at least five runs per variant, and separate cold-cache and warm-cache results. Its stated limits are lab data, single-session workloads, and one hardware configuration. The full benchmark has 24 cases, twice as many as the report, and you can get the <a href="https://github.com/devart-dbforge/dbforge-performance-cookbook/tree/main/benchmarks/indexing" target="_blank" rel="noopener">SQL Server index benchmark scripts</a> and results for all of them on GitHub.

## Missing indexes: the most expensive problem

In the report's first case, an equality search that returned 100 of 2 million rows took 235 ms with a clustered index scan and 0.52 ms with an index seek, which is 456 times faster. In the second case, a TOP 100 query sorted by a column without an index read all 5 million rows and spent about 790 ms of CPU sorting rows it then discarded. With an index on the sort column, it ran 710 times faster.

For a step-by-step guide, see how to <a href="https://www.devart.com/dbforge/sql/studio/find-missing-indexes-sql-server.html" target="_blank" rel="noopener">find and fix missing indexes in SQL Server</a>. Check every suggestion against your actual workload first, because adding indexes indiscriminately increases storage and slows down data modification.

## Unused and duplicate indexes slow down writes

In the benchmark, ten unused nonclustered indexes made a 100,000-row INSERT 16.8 times longer and added 103 MB of log. SQL Server also accepted two identical indexes on one column without a warning, and the duplicate made a 100,000-row DELETE 92% slower.

Zero reads in usage statistics are a signal to investigate. Before you drop a duplicate, check that no index hint or forced plan references it by name.

## Fragmentation or page density: which one to monitor

At 99.3% fragmentation, a cold-cache range scan in the benchmark was 3.1 times slower than after a rebuild. An index at 0% fragmentation and 50% page density needed almost twice as many logical reads for the same range scan, so the report advises adding `avg_page_space_used_in_percent` to your monitoring.

To analyze <a href="https://www.devart.com/dbforge/sql/studio/index-manager.html" target="_blank" rel="noopener">SQL Server index fragmentation</a> and rebuild or reorganize indexes in a GUI, you can use Index Manager in dbForge Studio for SQL Server.

## Rebuild, reorganize, or update statistics

According to the report, stale statistics made SQL Server estimate 1 row for a value that matched 1,000,000 rows. It chose a million key lookups and ran 7.8 times slower. REORGANIZE left that plan in place because it does not update statistics, and `UPDATE STATISTICS WITH FULLSCAN` fixed it in 2 seconds. If your maintenance job uses REORGANIZE, add a statistics update to the same job.

## Automating index maintenance

In the benchmark's maintenance tests, over 10 change cycles, threshold-based maintenance kept query time within 1% of a nightly full rebuild at 34% of its maintenance time and 22% of its log volume. The thresholds were simple: rebuild above 30% fragmentation, reorganize plus a statistics update between 5% and 30%. Statistics-only maintenance was cheaper still, and queries stayed 20 to 50% slower than with rebuild-all and no faster than with no maintenance at all.

## Index design: INCLUDE columns and GUID keys

In the report's index design cases, two INCLUDE columns removed 4,553 key lookups and cut reads 765-fold. They also made an UPDATE of an included column 23 times slower, so in this test the index paid off above about 195 reads per 100,000-row update. A random GUID clustered key made a 1-million-row load 3.6 times longer than IDENTITY and left the table at 99.2% fragmentation.

## Which tools cover these tasks

The last chapter of the report helps you compare index tuning tools for SQL Server performance: six tools, from built-in SQL Server tools to dbForge Studio for SQL Server, on 9 tasks. Each answer is checked against official documentation, with no ratings. The tasks run from finding missing and unused indexes and checking fragmentation to scheduling maintenance, analyzing execution plans, and creating indexes in a GUI.

To see the A and B plans of each case side by side, you can run the scripts in dbForge Studio for SQL Server and compare them in <a href="https://www.devart.com/dbforge/sql/studio/sql-query-profiler.html" target="_blank" rel="noopener">Query Profiler</a>.

## Next steps

1. Add the missing indexes for your frequent selective and top-N queries.
2. Refresh statistics after loads that add new values.
3. Add page density to your fragmentation checks and move from rebuild-all to thresholds.
4. Rerun the cases from the <a href="https://www.devart.com/white-papers-landing/sql-server-index-health-benchmark-report-2027.pdf" target="_blank" rel="noopener">SQL Server index maintenance benchmark</a> on your own hardware, because results depend on hardware and configuration.

To rerun the cases, compare plans, and fix fragmentation in one place, try <a href="https://www.devart.com/dbforge/sql/studio/" target="_blank" rel="noopener">dbForge Studio for SQL Server</a>.

## FAQ

### What are the best tools for finding missing indexes in SQL Server?

The report compares six tools on this task, from built-in SQL Server tools to dbForge Studio for SQL Server, and marks each as yes, partial, or no based on official documentation. Whatever tool you use, check its suggestions against your real workload, because extra indexes slow down writes.

### Does REORGANIZE update statistics in SQL Server?

No. In the benchmark, statistics stayed at their old state after REORGANIZE, and the query kept a plan 7.1 times slower than after REBUILD, which refreshes statistics with a full scan.

### How do I automate index maintenance in SQL Server?

Use thresholds. In the benchmark, rebuilding above 30% fragmentation and reorganizing with a statistics update between 5% and 30% matched a nightly full rebuild at 34% of its maintenance time. The report also recommends adding page density to the thresholds.

### Are INCLUDE columns free in SQL Server?

No. In the benchmark, two INCLUDE columns cut reads 765-fold and made updates of those columns 23 times slower. They pay off when reads clearly outnumber updates: about 195 reads per 100,000-row update in this test.

### How can I rerun the SQL Server index benchmark on my own server?

Get the scripts for all 24 cases from the <a href="https://github.com/devart-dbforge/dbforge-performance-cookbook/tree/main/benchmarks/indexing" target="_blank" rel="noopener">SQL Server index health benchmark on GitHub</a>: for each case, run `restore-baseline.sql` and then the case script. The folder also holds the A/B results, so you can compare your numbers with the ones in the benchmark.

<script type="application/ld+json">
{
  "@context": "https://schema.org",
  "@type": "FAQPage",
  "mainEntity": [
    {
      "@type": "Question",
      "name": "What are the best tools for finding missing indexes in SQL Server?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "The report compares six tools on this task, from built-in SQL Server tools to dbForge Studio for SQL Server, and marks each as yes, partial, or no based on official documentation. Whatever tool you use, check its suggestions against your real workload, because extra indexes slow down writes."
      }
    },
    {
      "@type": "Question",
      "name": "Does REORGANIZE update statistics in SQL Server?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "No. In the benchmark, statistics stayed at their old state after REORGANIZE, and the query kept a plan 7.1 times slower than after REBUILD, which refreshes statistics with a full scan."
      }
    },
    {
      "@type": "Question",
      "name": "How do I automate index maintenance in SQL Server?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Use thresholds. In the benchmark, rebuilding above 30% fragmentation and reorganizing with a statistics update between 5% and 30% matched a nightly full rebuild at 34% of its maintenance time. The report also recommends adding page density to the thresholds."
      }
    },
    {
      "@type": "Question",
      "name": "Are INCLUDE columns free in SQL Server?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "No. In the benchmark, two INCLUDE columns cut reads 765-fold and made updates of those columns 23 times slower. They pay off when reads clearly outnumber updates: about 195 reads per 100,000-row update in this test."
      }
    },
    {
      "@type": "Question",
      "name": "How can I rerun the SQL Server index benchmark on my own server?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Get the scripts for all 24 cases from the <a href='https://github.com/devart-dbforge/dbforge-performance-cookbook/tree/main/benchmarks/indexing'>SQL Server index health benchmark on GitHub</a>: for each case, run restore-baseline.sql and then the case script. The folder also holds the A/B results, so you can compare your numbers with the ones in the benchmark."
      }
    }
  ]
}
</script>
