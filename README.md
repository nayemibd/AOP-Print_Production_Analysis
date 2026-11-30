AOP Print Production Analysis







📊 Project Overview

AOP Print Production Analysis is an end-to-end Business Intelligence project designed to analyze All Over Print (AOP) manufacturing production performance.

The project combines Oracle SQL and Microsoft Power BI to transform production data into meaningful business insights through interactive dashboards, production reports, and performance KPIs.

It covers production quantity, rejection analysis, print type classification, machine group performance, and Inhouse vs SubCon production monitoring.

🎯 Business Objectives

Monitor daily AOP printing production.

Analyze total production and rejection quantities.

Compare Inhouse and SubCon production performance.

Evaluate print type-wise production.

Monitor machine group-wise production.

Identify production trends and operational inefficiencies.

Support management decision-making through BI reporting.

🛠️ Technology Stack

Technology

Purpose

Oracle Database

Production data source

Oracle SQL

Data extraction and aggregation

Microsoft Power BI

Interactive reporting

Power Query

Data transformation

DAX

KPI calculations

Excel / CSV

Sample data and documentation

GitHub

Version control and project documentation

📁 Project Modules

01. Oracle SQL

Production data extraction

Batch and PO mapping

Print type classification

Inhouse vs SubCon classification

Machine group analysis

Production and rejection aggregation

02. Power BI Dashboard

Executive production overview

Daily production trends

Print type-wise analysis

Machine group performance

Inhouse vs SubCon comparison

Desktop and mobile layouts

03. DAX Measures

Total Production Quantity

Total Reject Quantity

Rejection Percentage

Production Performance

Daily Production KPIs

04. Data Modeling

Production fact data

Batch mapping

Machine dimensions

Date dimensions

Print type classification

Business group classification

05. Reports

Daily Production Report

Print Type Analysis

Machine Group Analysis

Inhouse vs SubCon Report

Rejection Analysis

📈 Key Business KPIs

KPI

Description

Total Production

Total produced quantity

Total Rejection

Total rejected quantity

Rejection %

Reject Quantity / Production Quantity × 100

Inhouse Production

Production classified as Inhouse

SubCon Production

Production classified as SubCon

Print Type Production

Production by print category

Machine Group Production

Production by machine group

🖥️ Dashboard Views

Desktop Dashboard

Full-screen production analysis with interactive charts, KPI cards, slicers, and detailed reports.

Mobile Dashboard

Mobile-optimized reporting for quick production monitoring and management insights.

🔄 Project Data Flow

flowchart TD
    A[(Oracle ERP Database)]
    A --> B[Oracle SQL Queries]
    B --> C[Data Extraction]
    C --> D[Power Query]
    D --> E[Data Model]
    E --> F[DAX Measures]
    F --> G[Power BI Dashboard]
    G --> H[Desktop View]
    G --> I[Mobile View]
    H --> J[Business Insights]
    I --> J

📂 Repository Structure

01_SQL - Oracle SQL scripts

02_PowerBI - Power BI project files

03_DAX - DAX measures

04_Data_Model - Data model and dictionary

05_Reports - Report documentation and outputs

06_Sample_Data - Anonymized sample datasets

07_Documentation - Technical and business documentation

08_Screenshots - Dashboard screenshots

09_Flowcharts - Project process diagrams

🚀 Getting Started

Clone or download this repository.

Review the Oracle SQL scripts.

Configure your authorized Oracle database connection.

Open the Power BI .pbix file.

Configure Power Query data sources.

Validate relationships and DAX measures.

Refresh the dataset.

Review Desktop and Mobile report layouts.

See 07_Documentation/Setup_Guide.md for detailed instructions.

🔐 Data Privacy

This public repository is intended for portfolio and educational documentation.

No database credentials should be committed.

No confidential production records should be published.

Sample datasets must be anonymized.

Company-specific information should only be shared with authorization.

📌 Project Status

Ongoing Development

👨‍💻 Author

AOP Print Production Analytics Project

⭐ Purpose

Demonstrating practical Business Intelligence, Oracle SQL development, production analytics, and Power BI dashboard engineering in the textile printing manufacturing domain.
