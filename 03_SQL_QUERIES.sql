SELECT BU.Unit_ID,D.Name AS Donor_Name,D.Blood_Group,BU.Collection_Date,BU.Expiry_Date,BU.Status
FROM BLOOD_UNIT BU
INNER JOIN DONOR D ON BU.Donor_ID=D.Donor_ID
ORDER BY BU.Collection_Date DESC;

SELECT BT.Test_ID,D.Name AS Donor_Name,BU.Blood_Group,BT.HIV_Test,BT.Hepatitis_Test,BT.Malaria_Test,BT.Result
FROM BLOOD_TEST BT
INNER JOIN BLOOD_UNIT BU ON BT.Unit_ID=BU.Unit_ID
INNER JOIN DONOR D ON BU.Donor_ID=D.Donor_ID
ORDER BY BT.Test_ID;

SELECT I.Issue_ID,H.Name AS Hospital_Name,BU.Blood_Group,BU.Unit_ID,I.Issue_Date,BR.Quantity
FROM ISSUE I
INNER JOIN BLOOD_REQUEST BR ON I.Request_ID=BR.Request_ID
INNER JOIN HOSPITAL H ON BR.Hospital_ID=H.Hospital_ID
INNER JOIN BLOOD_UNIT BU ON I.Unit_ID=BU.Unit_ID
ORDER BY I.Issue_Date;

SELECT BR.Request_ID,H.Name AS Hospital_Name,H.Address AS Hospital_Address,BR.Blood_Group,BR.Quantity,BR.Request_Date,BR.Status
FROM BLOOD_REQUEST BR
INNER JOIN HOSPITAL H ON BR.Hospital_ID=H.Hospital_ID
ORDER BY BR.Request_Date DESC;

SELECT D.Donor_ID,D.Name,D.Blood_Group,D.Age,BU.Unit_ID,BU.Collection_Date,BU.Status
FROM DONOR D
LEFT JOIN BLOOD_UNIT BU ON D.Donor_ID=BU.Donor_ID
ORDER BY D.Donor_ID;

SELECT BU.Unit_ID,BU.Blood_Group,BU.Collection_Date,BU.Status,BT.Result
FROM BLOOD_UNIT BU
LEFT JOIN BLOOD_TEST BT ON BU.Unit_ID=BT.Unit_ID
ORDER BY BU.Unit_ID;

SELECT BR.Request_ID,H.Name AS Hospital_Name,BR.Blood_Group,BR.Quantity,BR.Status AS Request_Status,I.Issue_ID,I.Issue_Date
FROM BLOOD_REQUEST BR
LEFT JOIN HOSPITAL H ON BR.Hospital_ID=H.Hospital_ID
LEFT JOIN ISSUE I ON BR.Request_ID=I.Request_ID
ORDER BY BR.Request_Date;

SELECT Blood_Group,COUNT(*) AS Total_Units,SUM(CASE WHEN Status='Available' THEN 1 ELSE 0 END) AS Available,SUM(CASE WHEN Status='Issued' THEN 1 ELSE 0 END) AS Issued,SUM(CASE WHEN Status='Expired' THEN 1 ELSE 0 END) AS Expired,SUM(CASE WHEN Status='Quarantine' THEN 1 ELSE 0 END) AS Quarantine
FROM BLOOD_UNIT
GROUP BY Blood_Group
ORDER BY Blood_Group;

SELECT D.Donor_ID,D.Name,D.Blood_Group,COUNT(BU.Unit_ID) AS Total_Donations
FROM DONOR D
LEFT JOIN BLOOD_UNIT BU ON D.Donor_ID=BU.Donor_ID
GROUP BY D.Donor_ID,D.Name,D.Blood_Group
ORDER BY Total_Donations DESC;

SELECT H.Name AS Hospital_Name,BR.Status,COUNT(*) AS Request_Count
FROM BLOOD_REQUEST BR
INNER JOIN HOSPITAL H ON BR.Hospital_ID=H.Hospital_ID
GROUP BY H.Name,BR.Status
ORDER BY H.Name,BR.Status;

SELECT Result,COUNT(*) AS Total_Tests
FROM BLOOD_TEST
GROUP BY Result;

SELECT Blood_Group,SUM(Quantity) AS Total_Units_Requested,AVG(Quantity) AS Avg_Per_Request,MAX(Quantity) AS Max_Single_Request,MIN(Quantity) AS Min_Single_Request,COUNT(*) AS Total_Requests
FROM BLOOD_REQUEST
GROUP BY Blood_Group
ORDER BY Total_Units_Requested DESC;

SELECT Blood_Group,ROUND(AVG(Age),1) AS Avg_Donor_Age,MIN(Age) AS Youngest,MAX(Age) AS Oldest,COUNT(*) AS Donor_Count
FROM DONOR
GROUP BY Blood_Group
ORDER BY Blood_Group;

SELECT Blood_Group,COUNT(*) AS Units_Expiring_Soon
FROM BLOOD_UNIT
WHERE Status='Available'
AND Expiry_Date BETWEEN SYSDATE AND SYSDATE+30
GROUP BY Blood_Group;

SELECT Donor_ID,Name,Blood_Group,Contact
FROM DONOR
WHERE Donor_ID IN(
SELECT Donor_ID
FROM BLOOD_UNIT
GROUP BY Donor_ID
HAVING COUNT(*)>1
);

SELECT Hospital_ID,Name,Address,Contact
FROM HOSPITAL
WHERE Hospital_ID IN(
SELECT DISTINCT Hospital_ID
FROM BLOOD_REQUEST
);

SELECT Unit_ID,Blood_Group,Collection_Date,Expiry_Date,Status
FROM BLOOD_UNIT
WHERE Unit_ID IN(
SELECT Unit_ID
FROM BLOOD_TEST
WHERE Result='Safe'
)
AND Status='Available';

SELECT D.Name,D.Blood_Group,BU.Collection_Date
FROM DONOR D
INNER JOIN BLOOD_UNIT BU ON D.Donor_ID=BU.Donor_ID
WHERE BU.Collection_Date=(
SELECT MAX(Collection_Date) FROM BLOOD_UNIT
);

SELECT Blood_Group,Available_Count
FROM(
SELECT Blood_Group,COUNT(*) AS Available_Count
FROM BLOOD_UNIT
WHERE Status='Available'
GROUP BY Blood_Group
) AVAIL
WHERE Available_Count>(
SELECT AVG(CNT)
FROM(
SELECT COUNT(*) AS CNT
FROM BLOOD_UNIT
WHERE Status='Available'
GROUP BY Blood_Group
)
);

SELECT Blood_Group,Total_Requested,RANK() OVER(ORDER BY Total_Requested DESC) AS Demand_Rank
FROM(
SELECT Blood_Group,SUM(Quantity) AS Total_Requested
FROM BLOOD_REQUEST
GROUP BY Blood_Group
);

SELECT D.Name,D.Blood_Group,D.Last_Donation_Date
FROM DONOR D
WHERE D.Donor_ID NOT IN(
SELECT DISTINCT BU.Donor_ID
FROM BLOOD_UNIT BU
WHERE BU.Unit_ID IN(
SELECT Unit_ID FROM ISSUE
)
);

CREATE OR REPLACE VIEW VW_AVAILABLE_BLOOD AS
SELECT BU.Unit_ID,D.Name AS Donor_Name,BU.Blood_Group,BU.Collection_Date,BU.Expiry_Date,TRUNC(BU.Expiry_Date-SYSDATE) AS Days_Until_Expiry,BT.Result AS Test_Result
FROM BLOOD_UNIT BU
JOIN DONOR D ON BU.Donor_ID=BU.Donor_ID
JOIN BLOOD_TEST BT ON BU.Unit_ID=BT.Unit_ID
WHERE BU.Status='Available'
AND BT.Result='Safe';

CREATE OR REPLACE VIEW VW_REQUEST_STATUS AS
SELECT BR.Request_ID,H.Name AS Hospital,H.Contact AS Hospital_Contact,BR.Blood_Group,BR.Quantity,BR.Request_Date,BR.Status,COUNT(I.Issue_ID) AS Units_Issued
FROM BLOOD_REQUEST BR
JOIN HOSPITAL H ON BR.Hospital_ID=H.Hospital_ID
LEFT JOIN ISSUE I ON BR.Request_ID=I.Request_ID
GROUP BY BR.Request_ID,H.Name,H.Contact,BR.Blood_Group,BR.Quantity,BR.Request_Date,BR.Status;

CREATE OR REPLACE VIEW VW_DONOR_HISTORY AS
SELECT D.Donor_ID,D.Name,D.Age,D.Gender,D.Blood_Group,D.Contact,D.Address,COUNT(BU.Unit_ID) AS Total_Donations,MAX(BU.Collection_Date) AS Last_Donation
FROM DONOR D
LEFT JOIN BLOOD_UNIT BU ON D.Donor_ID=BU.Donor_ID
GROUP BY D.Donor_ID,D.Name,D.Age,D.Gender,D.Blood_Group,D.Contact,D.Address;

CREATE OR REPLACE VIEW VW_BLOOD_INVENTORY AS
SELECT Blood_Group,COUNT(*) AS Total_Units,SUM(CASE WHEN Status='Available' THEN 1 ELSE 0 END) AS Available,SUM(CASE WHEN Status='Issued' THEN 1 ELSE 0 END) AS Issued,SUM(CASE WHEN Status='Expired' THEN 1 ELSE 0 END) AS Expired,SUM(CASE WHEN Status='Quarantine' THEN 1 ELSE 0 END) AS Quarantine
FROM BLOOD_UNIT
GROUP BY Blood_Group
ORDER BY Blood_Group;

CREATE OR REPLACE VIEW VW_CRITICAL_STOCK AS
SELECT Blood_Group,Available AS Units_Left
FROM VW_BLOOD_INVENTORY
WHERE Available<2;

SELECT * FROM VW_BLOOD_INVENTORY;
SELECT * FROM VW_CRITICAL_STOCK;