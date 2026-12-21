---
layout: default
title: "dbForge 2026.3 adds the integrated PostgreSQL Database Designer"
description: "Database Designer for PostgreSQL in dbForge Studio for PostgreSQL 2026.3: interactive diagrams for tables, views, materialized views, functions, and procedures, physical and virtual relationships, and export to image."
tags: 
- PostgreSQL
- Postgres
- Database
- PostgreSQL Database Designer
---

dbForge 2026.3, released on December 9, 2026, brings the integrated [PostgreSQL Database Designer](https://www.devart.com/dbforge/postgresql/studio/database-designer.html) to dbForge Studio for PostgreSQL. It shows database objects and their relationships on an interactive diagram, where you manage them visually and review the DDL script before applying changes.

## Visualize an existing PostgreSQL database

Create a diagram from **File > New > Database Diagram** or **Database > Database Diagram**, then drag objects from Database Explorer. Dragging the whole database node adds all supported objects at once, and tables linked by foreign keys appear with their relationships. You can also right-click selected objects there and choose **Send to > Database Diagram**.

A diagram needs an active connection and remains tied to it, so a reopened diagram reflects changes to the objects on it. Step-by-step instructions are in the [database diagram documentation](https://docs.devart.com/studio-for-postgresql/database-diagram/database-diagram-overview.html).

## Design and edit objects visually

Each object type has its own colored shape: tables, views, and materialized views show columns, while functions and procedures show parameters. You can create a new table, function, or procedure right on the diagram or double-click an existing one to edit it.

Before applying anything, you can generate the DDL script and review it in a new SQL window. Rearranging shapes or adding notes never changes your database.

## Physical and virtual relationships

Relationships appear as lines in IE or IDEF1X notation. A physical relationship, drawn with **New Relation** on the Database Diagram toolbar, creates a FOREIGN KEY constraint in the database, with delete and update rules such as CASCADE or SET NULL.

A virtual relationship, added with **New Virtual Relation**, exists only on the diagram and never modifies the schema. Use it to document how tables relate, and Virtual Relation Manager can later turn it into a physical one.

## Keep large diagrams organized

Group objects into named, colored containers: moving a container moves everything inside, and relationships stay intact. Arrange shapes automatically or align and resize them by hand. Diagram Overview shows a miniature of the whole layout, Document Outline lists all elements as a tree, and Zoom and Find help you move around.

## Document, export, and print the design

Add notes, images such as a logo, and stamps with the author, company, project name, version, and date. Tables on the diagram can show or hide constraints, indexes, and triggers, and you choose how much column detail to display.

The diagram is saved as a .dbd file with its connection details, virtual relationships, and layout. You can also print it or export it to BMP, JPG, GIF, PNG, TIF, or EMF.

## More for PostgreSQL in dbForge 2026.3

The release also brings SCRAM-SHA-256-PLUS authentication for PostgreSQL servers with strict enterprise security requirements, the integrated dbForge MCP Server for connecting an AI client, and much more. See the [full list of dbForge 2026.3 updates](https://www.devart.com/blog/whats-new-in-dbforge-2026-3.html).

## How to get dbForge 2026.3

Existing users can get it from **Help > Check for Updates**. To design and document your databases on one diagram, download [dbForge Studio for PostgreSQL](https://www.devart.com/dbforge/postgresql/studio/) for a free trial.

## FAQ

### Does dbForge Studio for PostgreSQL have a database designer?

Yes. Starting with version 2026.3, it includes Database Designer for PostgreSQL, which shows tables, views, materialized views, functions, and procedures with their relationships on interactive diagrams.

### Do changes on the diagram modify my database?

Only applied changes to database objects and foreign keys do. Layout, notes, containers, and virtual relationships stay in the diagram file.

### How do I export a PostgreSQL database diagram to an image?

Right-click the diagram, select **Export to Image**, and choose BMP, JPG, GIF, PNG, TIF, or EMF. For very large diagrams, the documentation recommends EMF.

<script type="application/ld+json">
{
  "@context": "https://schema.org",
  "@type": "FAQPage",
  "mainEntity": [
    {
      "@type": "Question",
      "name": "Does dbForge Studio for PostgreSQL have a database designer?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. Starting with version 2026.3, it includes Database Designer for PostgreSQL, which shows tables, views, materialized views, functions, and procedures with their relationships on interactive diagrams."
      }
    },
    {
      "@type": "Question",
      "name": "Do changes on the diagram modify my database?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Only applied changes to database objects and foreign keys do. Layout, notes, containers, and virtual relationships stay in the diagram file."
      }
    },
    {
      "@type": "Question",
      "name": "How do I export a PostgreSQL database diagram to an image?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Right-click the diagram, select Export to Image, and choose BMP, JPG, GIF, PNG, TIF, or EMF. For very large diagrams, the documentation recommends EMF."
      }
    }
  ]
}
</script>
