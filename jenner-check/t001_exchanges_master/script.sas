/* ===================================================================== */
/* SECTION 2: EXCHANGE MASTER DATA CREATION                              */
/* Adapted from "Crypto Data Model.sas" (Rishav-raj-github)              */
/* Original wrote to LIBNAME arblib "C:\CryptoArb\Data"; here it targets  */
/* the WORK library so the bundle runs anywhere. Logic is unchanged.     */
/* ===================================================================== */

DATA work.exchanges (LABEL="Cryptocurrency Exchange Master Data");
    LENGTH
        ExchangeID     $3
        ExchangeName   $20
        Country        $20
        FeeTier        $10;

    FORMAT
        LaunchDate     DATE9.
        LastUpdated    DATETIME20.;

    INFORMAT
        LaunchDate     DATE9.
        LastUpdated    DATETIME20.;

    INPUT
        ExchangeID    $
        ExchangeName  $
        FeeRate
        Country       $
        LaunchDate    :DATE9.
        HasFiat       $
        FeeTier       $;

    /* Calculate effective fee based on volume tier */
    EffectiveFee = FeeRate;
    IF FeeTier = 'VIP' THEN EffectiveFee = FeeRate * 0.7;
    IF FeeTier = 'PRO' THEN EffectiveFee = FeeRate * 0.85;

    /* Set last updated timestamp */
    LastUpdated = DATETIME();

    /* Add calculated fields */
    Region = UPCASE(Country);
    ExchangeType = IFC(HasFiat='Y','Fiat','Crypto');

    /* Data validation checks */
    IF missing(ExchangeID) THEN
        PUT "WARNING: Missing ExchangeID for record " _N_;

    DATALINES;
BIN Binance 0.10 Malta 14JUL2017 Y PRO
COI Coinbase 0.50 USA 20JUN2012 Y VIP
KRA Kraken 0.25 USA 28SEP2011 Y STANDARD
FTX FTX 0.20 Bahamas 01MAY2019 Y PRO
BYB Bybit 0.15 Singapore 11MAR2018 N STANDARD
;
RUN;

PROC DATASETS LIBRARY=work NOLIST;
    MODIFY exchanges;
    INDEX CREATE ExchangeID;
    INDEX CREATE Country;
QUIT;

PROC PRINT DATA=work.exchanges LABEL;
    TITLE 'Cryptocurrency Exchange Master Data';
RUN;
