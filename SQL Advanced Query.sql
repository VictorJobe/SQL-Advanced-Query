--Problem Statement (AdventureWorks)

--Write a single SQL script (SQL Server) that uses at least 3 CTEs to produce the following:

--Monthly average ticket size (average order value per month).

--Month-over-month % change in average ticket size.

--Evolution of total sales over time — monthly revenue and YTD cumulative revenue.

--Top customers by total spend (parameterizable Top-N).

--For each customer, the most purchased product (by quantity).



DECLARE @TopN INT = 10;

WITH
OrderLines AS (
    SELECT
        SH.SalesOrderID,
        SH.OrderDate,
        SH.CustomerID,
        SD.ProductID,
        SD.OrderQty,
        SD.LineTotal
    FROM Sales.SalesOrderHeader AS SH
    JOIN Sales.SalesOrderDetail AS SD
        ON SH.SalesOrderID = SD.SalesOrderID
),
OrdersAggregated AS (
    SELECT
        YEAR(OrderDate) AS [Year],
        MONTH(OrderDate) AS [Month],
        SalesOrderID,
        CustomerID,
        SUM(LineTotal) AS OrderTotal
    FROM OrderLines
    GROUP BY YEAR(OrderDate), MONTH(OrderDate), SalesOrderID, CustomerID
),
MonthlyTicket AS (
    SELECT
        [Year],
        [Month],
        AVG(OrderTotal) AS AvgTicket
    FROM OrdersAggregated
    GROUP BY [Year], [Month]
),
MonthlyTicketMoM AS (
    SELECT
        [Year],
        [Month],
        AvgTicket,
        LAG(AvgTicket) OVER (ORDER BY [Year], [Month]) AS PrevAvgTicket,
        ROUND(
            (AvgTicket - LAG(AvgTicket) OVER (ORDER BY [Year], [Month]))
            / NULLIF(LAG(AvgTicket) OVER (ORDER BY [Year], [Month]), 0) * 100.0, 2
        ) AS MoM_ChangePct
    FROM MonthlyTicket
),
MonthlyRevenue AS (
    SELECT
        [Year],
        [Month],
        SUM(OrderTotal) AS MonthlyRevenue
    FROM OrdersAggregated
    GROUP BY [Year], [Month]
),
MonthlyRevenueYTD AS (
    SELECT
        [Year],
        [Month],
        MonthlyRevenue,
        SUM(MonthlyRevenue) OVER (
            PARTITION BY [Year]
            ORDER BY [Year], [Month]
        ) AS RevenueYTD
    FROM MonthlyRevenue
),
CustomerSpend AS (
    SELECT
        OL.CustomerID,
        SUM(OL.LineTotal) AS TotalSpend
    FROM OrderLines AS OL
    GROUP BY OL.CustomerID
),
CustomerNames AS (
    SELECT
        C.CustomerID,
        COALESCE(P.FirstName + ' ' + P.LastName, S.Name) AS CustomerName
    FROM Sales.Customer AS C
    LEFT JOIN Person.Person AS P
        ON C.PersonID = P.BusinessEntityID
    LEFT JOIN Sales.Store AS S
        ON C.StoreID = S.BusinessEntityID
),
CustomerProductQty AS (
    SELECT
        OL.CustomerID,
        OL.ProductID,
        SUM(OL.OrderQty) AS TotalQty
    FROM OrderLines AS OL
    GROUP BY OL.CustomerID, OL.ProductID
),
CustomerTopProduct AS (
    SELECT
        CPQ.CustomerID,
        CPQ.ProductID,
        CPQ.TotalQty,
        RANK() OVER (
            PARTITION BY CPQ.CustomerID
            ORDER BY CPQ.TotalQty DESC, CPQ.ProductID
        ) AS rnk
    FROM CustomerProductQty AS CPQ
),
TopCustomers AS (
    SELECT TOP (@TopN)
        CS.CustomerID,
        CN.CustomerName,
        CS.TotalSpend
    FROM CustomerSpend AS CS
    LEFT JOIN CustomerNames AS CN
        ON CS.CustomerID = CN.CustomerID
    ORDER BY CS.TotalSpend DESC, CS.CustomerID
)
SELECT
    MTM.[Year],
    MTM.[Month],
    CAST(MTM.AvgTicket AS DECIMAL(18,2)) AS AvgTicket,
    MTM.MoM_ChangePct,
    MR.MonthlyRevenue,
    MR.RevenueYTD,
    TC.CustomerID,
    TC.CustomerName,
    TC.TotalSpend,
    PR.Name AS TopProductName,
    CTP.TotalQty AS TopProductQty
FROM MonthlyTicketMoM MTM
JOIN MonthlyRevenueYTD MR
    ON MTM.[Year] = MR.[Year] AND MTM.[Month] = MR.[Month]
JOIN TopCustomers TC
    ON 1=1 -- join cross to show top customers for all months (adjust as needed)
JOIN CustomerTopProduct CTP
    ON TC.CustomerID = CTP.CustomerID AND CTP.rnk = 1
JOIN Production.Product PR
    ON CTP.ProductID = PR.ProductID
ORDER BY MTM.[Year], MTM.[Month], TC.TotalSpend DESC;
