/* ===================================================================== */
/* SECTION 3: CRYPTO ASSETS MASTER DATA                                  */
/* Adapted from "Crypto Data Model.sas" (Rishav-raj-github)              */
/* Original wrote to LIBNAME arblib "C:\CryptoArb\Data"; here it targets  */
/* the WORK library so the bundle runs anywhere. Logic is unchanged.     */
/* ===================================================================== */

DATA work.assets (LABEL="Cryptocurrency Asset Master Data");
    LENGTH
        AssetID       $5
        AssetName     $20
        Blockchain    $15;

    FORMAT
        MarketCap     DOLLAR20.
        CirculatingSupply COMMA20.;

    INFORMAT
        LaunchDate    DATE9.;

    INPUT
        AssetID       $
        AssetName     $
        MarketCap
        CirculatingSupply
        LaunchDate    :DATE9.
        Blockchain    $;

    /* Calculate market dominance */
    TotalMarketCap = 1000000000000; /* Placeholder for total crypto market cap */
    MarketDominance = (MarketCap / TotalMarketCap) * 100;

    /* Age calculation */
    AssetAge = INTCK('YEAR', LaunchDate, TODAY());

    /* Risk classification */
    IF MarketCap > 10000000000 THEN RiskCategory = 'Low';
    ELSE IF MarketCap > 1000000000 THEN RiskCategory = 'Medium';
    ELSE RiskCategory = 'High';

    DATALINES;
BTC   Bitcoin      500000000000  18700000  03JAN2009  Bitcoin
ETH   Ethereum     200000000000  120000000 30JUL2015  Ethereum
SOL   Solana       10000000000   350000000 16MAR2020  Solana
ADA   Cardano      15000000000   340000000 01OCT2017  Cardano
XRP   XRP          25000000000   480000000 03AUG2013  Ripple
;
RUN;

PROC PRINT DATA=work.assets LABEL;
    TITLE 'Cryptocurrency Asset Master Data';
    VAR AssetID AssetName MarketCap MarketDominance AssetAge RiskCategory;
RUN;
