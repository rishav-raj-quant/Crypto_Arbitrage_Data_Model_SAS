# Crypto Arbitrage Data Model — SAS

This repository contains a SAS program and a short PDF describing a data model for exploring cryptocurrency exchange and asset information, fees and cross-exchange arbitrage calculations.

## What the SAS program covers

- Creates example exchange and asset master tables.
- Calculates effective fees from sample fee tiers.
- Adds fields such as market dominance and asset age.
- Includes data-quality checks and SAS data-management steps.
- Provides a starting point for comparing prices and costs across exchanges.

## Data and assumptions

The program currently uses inline sample records and placeholder values. For example, the exchange table includes historical sample entries, and the total crypto market-cap value is hard-coded as a placeholder. The SAS libraries are set to local Windows paths (`C:\CryptoArb\Data` and `C:\CryptoArb\Backup`); change these paths to locations available in your SAS environment before running the program.

It does not connect to live exchange APIs or execute arbitrage trades. The sample output should not be interpreted as evidence of a real trading opportunity.

## Run

Open `Crypto Data Model.sas` in SAS Studio or a compatible SAS environment. Update the `LIBNAME` locations and replace the sample records with a documented dataset before using the calculations for research.

The PDF contains supporting project notes. This is a data-modelling exercise, not a live arbitrage system or investment recommendation.
