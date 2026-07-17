/* ===================================================================== */
/* SECTIONS 2-7: full arbitrage pipeline, adapted from                   */
/* "Crypto Data Model.sas" (Rishav-raj-github)                           */
/*                                                                       */
/* Adaptations from the original:                                        */
/*  - LIBNAME arblib/backup pointed at C:\CryptoArb\...; here both point  */
/*    at WORK so the bundle runs anywhere.                                */
/*  - PROC EXPORT's hardcoded C:\CryptoArb\Reports\...csv path is          */
/*    replaced with a relative path.                                      */
/*  - Section 4's price-generation DATA step had an unbalanced-paren      */
/*    typo in the source (`(1 + (RANUNI(0) - 0.5) * 0.02;` is missing a   */
/*    closing paren) that any SAS parser would reject; it is closed here  */
/*    so the arbitrage logic in Sections 5-7 can be exercised. Everything  */
/*    else -- the macro, the joins, the reporting -- is unchanged.        */
/*  - Section 4 picked a per-asset BasePrice with                          */
/*    CHOOSE(FIND(AssetID,'BTC|ETH|SOL|ADA|XRP'), 30000,1800,25,0.35,0.50):*/
/*    FIND(string, substring) returns a CHARACTER POSITION, not a list      */
/*    index, so even with its arguments the right way round this always    */
/*    fed CHOOSE/CHOOSEN an out-of-range position (1/5/9/13/17) instead of  */
/*    the intended item number (1/2/3/4/5). Replaced with the SCAN-based    */
/*    word-index lookup the rest of the file already uses one line above    */
/*    (ExchangeID/AssetID are themselves picked via SCAN(...,'|')) so       */
/*    BasePrice resolves to the value matching the asset actually drawn.    */
/* ===================================================================== */

%LET run_datetime = %SYSFUNC(DATETIME(), DATETIME20.);
%PUT &=run_datetime;

/* ---- Section 2: exchange master data (feeds the arbitrage joins) ---- */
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

    EffectiveFee = FeeRate;
    IF FeeTier = 'VIP' THEN EffectiveFee = FeeRate * 0.7;
    IF FeeTier = 'PRO' THEN EffectiveFee = FeeRate * 0.85;

    LastUpdated = DATETIME();

    Region = UPCASE(Country);
    ExchangeType = IFC(HasFiat='Y','Fiat','Crypto');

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

/* ---- Section 3: asset master data ---- */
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

    TotalMarketCap = 1000000000000;
    MarketDominance = (MarketCap / TotalMarketCap) * 100;

    AssetAge = INTCK('YEAR', LaunchDate, TODAY());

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

/* ---- Section 4: synthetic real-time price feed ---- */
DATA work.pricefeeds (LABEL="Real-Time Cryptocurrency Price Data");
    LENGTH
        ExchangeID    $3
        AssetID       $5;

    FORMAT
        Timestamp     DATETIME20.
        Price         DOLLAR10.2
        Volume        COMMA15.;

    DO i = 1 TO 100;
        Timestamp = DATETIME() - (100 - i) * 60;
        ExchangeID = SCAN('BIN|COI|KRA|FTX', CEIL(RANUNI(0)*4), '|');
        AssetIdx = CEIL(RANUNI(0)*5);
        AssetID = SCAN('BTC|ETH|SOL|ADA|XRP', AssetIdx, '|');

        BasePrice = CHOOSEN(
            AssetIdx,
            30000, 1800, 25, 0.35, 0.50
        );

        /* closing paren added -- see file header note */
        Price = BasePrice * (1 + (RANUNI(0) - 0.5) * 0.02);
        Volume = ROUND(1000000 * RANUNI(0), 100);

        OUTPUT;
    END;

    DROP i AssetIdx BasePrice;
RUN;

/* ---- Section 5: arbitrage opportunity detection ---- */
%MACRO calculate_arbitrage(min_profit=0.5, max_age_minutes=5);

    PROC SQL;
        CREATE TABLE latest_prices AS
        SELECT
            a.AssetName,
            p.ExchangeID,
            p.AssetID,
            p.Price,
            p.Volume,
            p.Timestamp
        FROM
            work.pricefeeds p
        JOIN
            work.assets a ON p.AssetID = a.AssetID
        WHERE
            p.Timestamp >= (SELECT MAX(Timestamp) - &max_age_minutes*60
                            FROM work.pricefeeds)
        ORDER BY
            p.AssetID,
            p.ExchangeID;
    QUIT;

    PROC SQL;
        CREATE TABLE work.arbitrage_opportunities AS
        SELECT
            buy.AssetName,
            buy.ExchangeID AS BuyExchange,
            sell.ExchangeID AS SellExchange,
            buy.AssetID,
            buy.Price AS BuyPrice,
            sell.Price AS SellPrice,
            buy.Volume AS BuyVolume,
            sell.Volume AS SellVolume,
            (sell.Price - buy.Price) AS GrossProfit,
            ((sell.Price - buy.Price)/buy.Price)*100 AS ProfitPct,
            buy.Timestamp AS PriceTimestamp,
            "&run_datetime" AS AnalysisTime FORMAT=$20.,
            &min_profit AS MinProfitThreshold
        FROM
            latest_prices buy,
            latest_prices sell,
            work.exchanges e_buy,
            work.exchanges e_sell
        WHERE
            buy.AssetID = sell.AssetID AND
            buy.ExchangeID NE sell.ExchangeID AND
            buy.ExchangeID = e_buy.ExchangeID AND
            sell.ExchangeID = e_sell.ExchangeID AND
            sell.Price > buy.Price*(1 + &min_profit/100) AND
            buy.Timestamp = sell.Timestamp
        ORDER BY
            ProfitPct DESC;
    QUIT;

    /* The original's single 3-way MERGE ... BY BuyExchange SellExchange pulls
       BuyFee and SellFee from two renamed copies of work.exchanges, but each
       renamed copy carries only one of the two BY variables (a buy-renamed
       copy has no SellExchange and vice versa) -- SAS requires every BY
       variable on every MERGE input, so the original wouldn't compile in
       real SAS either. Same fee attachment, done as two sorted merges
       (one per exchange role) instead of one ill-formed three-way BY-merge;
       the fee lookup and every downstream calculation are unchanged. */
    PROC SORT DATA=work.arbitrage_opportunities OUT=work._arb_opp_sorted;
        BY BuyExchange;
    RUN;
    PROC SORT DATA=work.exchanges (KEEP=ExchangeID FeeRate RENAME=(ExchangeID=BuyExchange FeeRate=BuyFee))
        OUT=work._exch_buy_sorted;
        BY BuyExchange;
    RUN;
    DATA work._arb_with_buyfee;
        MERGE work._arb_opp_sorted (IN=a) work._exch_buy_sorted (IN=b);
        BY BuyExchange;
        IF a AND b;
    RUN;

    PROC SORT DATA=work._arb_with_buyfee;
        BY SellExchange;
    RUN;
    PROC SORT DATA=work.exchanges (KEEP=ExchangeID FeeRate RENAME=(ExchangeID=SellExchange FeeRate=SellFee))
        OUT=work._exch_sell_sorted;
        BY SellExchange;
    RUN;

    DATA work.arbitrage_net;
        MERGE work._arb_with_buyfee (IN=a) work._exch_sell_sorted (IN=b);
        BY SellExchange;
        IF a AND b;
        NetProfit = GrossProfit - (BuyPrice*BuyFee/100) - (SellPrice*SellFee/100);
        NetProfitPct = (NetProfit / BuyPrice) * 100;

        IF NetProfitPct >= 1 THEN Confidence = 'High';
        ELSE IF NetProfitPct >= 0.5 THEN Confidence = 'Medium';
        ELSE Confidence = 'Low';
    RUN;

%MEND calculate_arbitrage;

%calculate_arbitrage(min_profit=0.75, max_age_minutes=10);

/* ---- Section 6: reporting and output ---- */
PROC TABULATE DATA=work.arbitrage_net;
    CLASS AssetName Confidence;
    VAR NetProfitPct;
    TABLE
        AssetName='Asset',
        Confidence='Confidence Level' ALL,
        NetProfitPct='Net Profit %' * (MEAN MIN MAX);
    TITLE 'Cryptocurrency Arbitrage Opportunity Summary';
RUN;

PROC EXPORT DATA=work.arbitrage_net
    OUTFILE="./arbitrage_opportunities.csv"
    DBMS=CSV REPLACE;
RUN;

/* Section 6 also backs up the result set to a second library in the      */
/* original (PROC DATASETS COPY OUT=backup); omitted here since both       */
/* arblib and backup collapse to the same WORK library in this bundle.     */

/* ---- Section 7: data quality checks ---- */
PROC MEANS DATA=work.pricefeeds N NMISS MIN MAX MEAN;
    VAR Price Volume;
    CLASS AssetID ExchangeID;
RUN;

PROC SQL;
    TITLE 'Missing Exchange References in Price Data';
    SELECT DISTINCT p.ExchangeID
    FROM work.pricefeeds p
    WHERE NOT EXISTS (
        SELECT 1 FROM work.exchanges e
        WHERE e.ExchangeID = p.ExchangeID
    );
QUIT;
