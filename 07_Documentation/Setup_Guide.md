AOP Print Production Analysis – Setup Guide

1. Prerequisites

Install or arrange access to:

Oracle Database (authorized access)

Oracle SQL Developer or another Oracle SQL client

Microsoft Power BI Desktop

Git

GitHub account

2. Clone the Repository

git clone https://github.com/YOUR_USERNAME/AOP-Print-Production-Analysis.git

cd AOP-Print-Production-Analysis

Replace YOUR_USERNAME with your GitHub username.

3. Oracle SQL Setup

Open Oracle SQL Developer.

Connect using your authorized database account.

Verify access to the required production tables.

Review SQL scripts inside 01_SQL/.

Execute the queries individually.

Validate production and rejection quantities against approved source reports.

Main Source Tables

Table

Purpose

subcon_production_dtls

Production and rejection details

subcon_production_mst

Production master information

pro_batch_create_dtls

Batch quantity and PO mapping

subcon_ord_dtls

Subcontract order details

subcon_ord_mst

Subcontract job information

lib_machine_name

Machine information

Table availability and schema access depend on the authorized database environment.

4. Power BI Setup

Open Microsoft Power BI Desktop.

Open 02_PowerBI/AOP_Print_Production_Analysis.pbix.

Select Transform Data.

Configure the authorized Oracle database connection.

Validate Power Query transformations.

Check table relationships.

Validate DAX measures.

Select Refresh.

Review Desktop and Mobile layouts.

5. Data Validation

Before publishing the dashboard, validate:

NULL values

Duplicate batch mappings

Missing machine IDs

Unmapped print types

Missing production dates

Negative or unusual quantities

Production and rejection totals against source reports

6. Publish Dashboard

Sign in to Power BI Service.

Publish the PBIX report to an authorized workspace.

Configure dataset credentials and refresh settings.

Test report access.

Open the report in the Power BI Mobile application.

Publishing and scheduled refresh require the appropriate organizational permissions and licensing.

7. GitHub Update Workflow

git add .
git commit -m "Update AOP production analysis"
git push origin main

8. Security Checklist

Never commit Oracle usernames or passwords.

Never publish confidential ERP data.

Use anonymized sample datasets.

Remove private server names and connection details.

Confirm company authorization before publishing SQL scripts or PBIX files.

9. Troubleshooting

Issue

Recommended Check

Oracle connection error

Verify connection and permissions

ORA-00979

Check SELECT and GROUP BY expressions

Missing production records

Validate date and company filters

Duplicate quantities

Check batch and PO mapping grain

Power BI refresh error

Verify credentials and data source

Incorrect KPI values

Validate DAX filter context and source totals

Mobile layout issue

Review phone canvas arrangement

Project: AOP Print Production Analysis
Database: Oracle
Reporting Platform: Microsoft Power BI
Repository: GitHub
