---
layout: default
title: "What's new in dbForge 2026.3 for SQL Server developers and DBAs"
description: "dbForge 2026.3 adds an integrated MCP Server, AI-powered code completion, Quick AI Plan Hint, SQL Server 2025 function support, refactoring commands, and Microsoft Entra ID authentication methods."
tags:
  - dbforge
  - sqlserver
  - mcp
  - ai
  - database
---

dbForge 2026.3, released on December 9, 2026, brings an integrated MCP Server to all four dbForge Studios and dbForge Edge, along with AI-powered code completion and Quick AI Plan Hint. For SQL Server, it adds support for SQL Server 2025 functions, refactoring commands for aliases and identifier quotes, more Microsoft Entra ID authentication methods, and TFS integration in dbForge Source Control for SSMS 22.

## Connect an AI client through the integrated dbForge MCP Server

AI clients write generic SQL in seconds, and to produce code for your databases they need your actual schemas. The integrated MCP Server in [dbForge Studios](https://www.devart.com/dbforge-studio.html) and dbForge Edge provides that access through the connections you have already configured. The client only needs the path to the MCP Server executable, and connection strings and passwords are not passed to it.

Setup takes a few steps in **Tools > Options > MCP Server > General**: enable the server, click **Configure** next to your AI client, and restart it. Once connected, the client can:

- Explore schemas through the same metadata cache that powers code completion
- Answer questions about your data by generating and executing SQL
- Run several statements in one request and get each result set separately
- Page through large query results without overwhelming its context window
- Format SQL with your active formatting profile
- Open generated scripts in the SQL Editor with the right connection, ready for review

The MCP Server is off by default and runs locally without opening a network port. You decide which MCP tools to expose on the Exposed Tools page, existing execution warnings apply to the client's queries, and you can monitor them and cancel running ones when necessary. Every operation stays within the permissions of the database user behind the connection.

## AI in the SQL Editor and Query Profiler

AI-powered code completion adds context-aware suggestions as you type in the Enterprise and Professional editions of dbForge Studios and dbForge Edge. It requires an active [dbForge AI Assistant](https://www.devart.com/dbforge/ai-assistant/) subscription.

Quick AI Plan Hint works on the same terms: it analyzes the execution plan of a SELECT query and returns recommendations for improving its performance. You can call it from the SQL Editor or from [Query Profiler](https://www.devart.com/dbforge/sql/studio/sql-query-profiler.html), which now has a unified interface across the dbForge ecosystem.

The editor also previews suggested code as ghost text before inserting it, and you can accept a suggestion at once, word by word, or line by line. This Smart Tag preview is turned on by default.

## SQL Server 2025 syntax and script cleanup

[dbForge tools for SQL Server](https://www.devart.com/dbforge/sql/) now handle SQL Server 2025 functions and the string concatenation operator in editing, validation, and formatting. Among them are REGEXP_LIKE, REGEXP_REPLACE, JSON_ARRAYAGG, JSON_OBJECTAGG, EDIT_DISTANCE, JARO_WINKLER_SIMILARITY, BASE64_ENCODE, and UNISTR.

Three additions help standardize your SQL code:

- A refactoring command that adds or removes the AS keyword in table, view, and subquery aliases, for a selected fragment or an entire script
- Configurable format actions that expand wildcards, qualify object names, and apply casing rules
- Replacement of double quotes around identifiers with square brackets, which helps imported and legacy code avoid QUOTED_IDENTIFIER issues

## Connections and source control

For Azure SQL Database and supported Microsoft Fabric SQL endpoints, dbForge 2026.3 adds Microsoft Entra ID authentication with Service Principal, Device Code Flow, Managed Identity (including the MSI alias), Default, and Workload Identity. With application and managed identities, there are no stored passwords to keep, which makes cloud access more secure and enables automated operations.

[dbForge Source Control](https://www.devart.com/dbforge/sql/source-control/) restores TFS integration for SSMS 22, so you can keep your current repositories and workflows without downgrading Management Studio. This release also ends support for SQL Server 2000 across dbForge products.

## Beyond SQL Server

dbForge Studio for PostgreSQL and dbForge Edge gets the integrated [PostgreSQL Database Designer](https://www.devart.com/dbforge/postgresql/studio/database-designer.html), with interactive diagrams for tables, views, materialized views, functions, and procedures. dbForge Studio for Oracle adds visual execution plans that make costly operations easier to spot, MySQL SSH connections accept PuTTY keys in the PPK3 format, and PostgreSQL authentication now supports SCRAM-SHA-256-PLUS.

## How to get dbForge 2026.3

Existing users can install the release from **Help > Check for Updates**. To try the new features on your own databases, download any of the solutions in the [dbForge ecosystem](https://www.devart.com/dbforge/) for a free trial.

## FAQ

### Does dbForge Studio for SQL Server support SQL Server 2025?

Yes. Version 2026.3 also handles its new functions, such as REGEXP_LIKE and JSON_OBJECTAGG, and the string concatenation operator in editing, validation, and formatting.

### Does the dbForge MCP Server pass database passwords to the AI client?

No. It works through the connections configured in dbForge Studio, and the client only gets the path to the MCP Server executable.

### Do I need a subscription for AI-powered code completion?

Yes. It works in the Enterprise and Professional editions of dbForge Studios with an active dbForge AI Assistant subscription, and Quick AI Plan Hint has the same requirement.

<script type="application/ld+json">
{
  "@context": "https://schema.org",
  "@type": "FAQPage",
  "mainEntity": [
    {
      "@type": "Question",
      "name": "Does dbForge Studio for SQL Server support SQL Server 2025?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. Version 2026.3 also handles its new functions, such as REGEXP_LIKE and JSON_OBJECTAGG, and the string concatenation operator in editing, validation, and formatting."
      }
    },
    {
      "@type": "Question",
      "name": "Does the dbForge MCP Server pass database passwords to the AI client?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "No. It works through the connections configured in dbForge Studio, and the client only gets the path to the MCP Server executable."
      }
    },
    {
      "@type": "Question",
      "name": "Do I need a subscription for AI-powered code completion?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. It works in the Enterprise and Professional editions of dbForge Studios with an active dbForge AI Assistant subscription, and Quick AI Plan Hint has the same requirement."
      }
    }
  ]
}
</script>
