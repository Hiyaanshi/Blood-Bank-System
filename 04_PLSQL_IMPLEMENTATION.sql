SET SERVEROUTPUT ON SIZE UNLIMITED;

CREATE OR REPLACE FUNCTION FN_GET_AVAILABLE_UNITS(
p_blood_group IN VARCHAR2
)
RETURN NUMBER
AS
v_count NUMBER:=0;
v_valid_bg NUMBER:=0;
e_invalid_bg EXCEPTION;
BEGIN
SELECT COUNT(*) INTO v_valid_bg
FROM DUAL
WHERE p_blood_group IN('A+','A-','B+','B-','AB+','AB-','O+','O-');

IF v_valid_bg=0 THEN
RAISE e_invalid_bg;
END IF;

SELECT COUNT(*) INTO v_count
FROM BLOOD_UNIT
WHERE Blood_Group=UPPER(p_blood_group)
AND Status='Available';

RETURN v_count;

EXCEPTION
WHEN e_invalid_bg THEN
DBMS_OUTPUT.PUT_LINE('[ERROR] Invalid blood group: '||p_blood_group);
RETURN -1;
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('[INFO] No data found for blood group: '||p_blood_group);
RETURN 0;
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('[ERROR] Unexpected error in FN_GET_AVAILABLE_UNITS: '||SQLERRM);
RETURN -2;
END FN_GET_AVAILABLE_UNITS;
/

BEGIN
DBMS_OUTPUT.PUT_LINE('=== FUNCTION TEST ===');
DBMS_OUTPUT.PUT_LINE('O+ Available : '||FN_GET_AVAILABLE_UNITS('O+'));
DBMS_OUTPUT.PUT_LINE('B+ Available : '||FN_GET_AVAILABLE_UNITS('B+'));
DBMS_OUTPUT.PUT_LINE('A+ Available : '||FN_GET_AVAILABLE_UNITS('A+'));
DBMS_OUTPUT.PUT_LINE('XY (invalid) : '||FN_GET_AVAILABLE_UNITS('XY'));
END;
/

CREATE OR REPLACE PROCEDURE SP_ISSUE_BLOOD(
p_request_id IN NUMBER,
p_unit_id IN NUMBER,
p_message OUT VARCHAR2
)
AS
v_req_bg VARCHAR2(5);
v_unit_bg VARCHAR2(5);
v_unit_status VARCHAR2(15);
v_req_status VARCHAR2(15);
v_issue_id NUMBER;
v_issued_count NUMBER;
v_req_qty NUMBER;
e_unit_unavailable EXCEPTION;
e_bg_mismatch EXCEPTION;
e_req_fulfilled EXCEPTION;
e_unit_not_safe EXCEPTION;
BEGIN
SELECT Blood_Group,Status,Quantity
INTO v_req_bg,v_req_status,v_req_qty
FROM BLOOD_REQUEST
WHERE Request_ID=p_request_id;

SELECT Blood_Group,Status
INTO v_unit_bg,v_unit_status
FROM BLOOD_UNIT
WHERE Unit_ID=p_unit_id;

IF v_req_status='Fulfilled' THEN
RAISE e_req_fulfilled;
END IF;

IF v_unit_status<>'Available' THEN
RAISE e_unit_unavailable;
END IF;

IF v_unit_bg<>v_req_bg THEN
RAISE e_bg_mismatch;
END IF;

DECLARE
v_test_result VARCHAR2(10);
BEGIN
SELECT Result INTO v_test_result
FROM BLOOD_TEST
WHERE Unit_ID=p_unit_id;

IF v_test_result='Unsafe' THEN
RAISE e_unit_not_safe;
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
p_message:='ERROR: Unit '||p_unit_id||' has no test record.';
RETURN;
END;

SELECT SEQ_ISSUE.NEXTVAL INTO v_issue_id FROM DUAL;

INSERT INTO ISSUE(Issue_ID,Request_ID,Unit_ID,Issue_Date)
VALUES(v_issue_id,p_request_id,p_unit_id,SYSDATE);

SELECT COUNT(*) INTO v_issued_count
FROM ISSUE
WHERE Request_ID=p_request_id;

IF v_issued_count>=v_req_qty THEN
UPDATE BLOOD_REQUEST
SET Status='Fulfilled'
WHERE Request_ID=p_request_id;
ELSE
UPDATE BLOOD_REQUEST
SET Status='Partial'
WHERE Request_ID=p_request_id;
END IF;

COMMIT;

p_message:='SUCCESS: Unit '||p_unit_id||' issued for Request '||p_request_id||' on '||TO_CHAR(SYSDATE,'DD-MON-YYYY');

EXCEPTION
WHEN e_unit_unavailable THEN
ROLLBACK;
p_message:='ERROR: Unit '||p_unit_id||' is not available (Status: '||v_unit_status||')';
WHEN e_bg_mismatch THEN
ROLLBACK;
p_message:='ERROR: Blood group mismatch. Request needs '||v_req_bg||' but unit has '||v_unit_bg;
WHEN e_req_fulfilled THEN
ROLLBACK;
p_message:='ERROR: Request '||p_request_id||' is already fully fulfilled.';
WHEN e_unit_not_safe THEN
ROLLBACK;
p_message:='ERROR: Unit '||p_unit_id||' failed safety test. Cannot be issued.';
WHEN NO_DATA_FOUND THEN
ROLLBACK;
p_message:='ERROR: Request ID '||p_request_id||' or Unit ID '||p_unit_id||' not found.';
WHEN OTHERS THEN
ROLLBACK;
p_message:='ERROR: Unexpected error - '||SQLERRM;
END SP_ISSUE_BLOOD;
/

DECLARE
v_msg VARCHAR2(500);
BEGIN
DBMS_OUTPUT.PUT_LINE('=== PROCEDURE TEST ===');
SP_ISSUE_BLOOD(3,3,v_msg);
DBMS_OUTPUT.PUT_LINE('Test 1: '||v_msg);
SP_ISSUE_BLOOD(4,8,v_msg);
DBMS_OUTPUT.PUT_LINE('Test 2: '||v_msg);
SP_ISSUE_BLOOD(999,1,v_msg);
DBMS_OUTPUT.PUT_LINE('Test 3: '||v_msg);
END;
/

CREATE OR REPLACE TRIGGER TRG_UPDATE_UNIT_STATUS
AFTER INSERT ON ISSUE
FOR EACH ROW
BEGIN
UPDATE BLOOD_UNIT
SET Status='Issued'
WHERE Unit_ID=:NEW.Unit_ID;

DBMS_OUTPUT.PUT_LINE('[TRIGGER TRG_UPDATE_UNIT_STATUS] Unit '||:NEW.Unit_ID||' status changed to Issued on '||TO_CHAR(:NEW.Issue_Date,'DD-MON-YYYY'));
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('[TRIGGER ERROR] Could not update Unit '||:NEW.Unit_ID||': '||SQLERRM);
END TRG_UPDATE_UNIT_STATUS;
/

SELECT TRIGGER_NAME,STATUS,TRIGGER_TYPE
FROM USER_TRIGGERS
WHERE TRIGGER_NAME='TRG_UPDATE_UNIT_STATUS';

BEGIN
DBMS_OUTPUT.PUT_LINE('=== TRIGGER DEMONSTRATION ===');

FOR r IN(SELECT Status FROM BLOOD_UNIT WHERE Unit_ID=5) LOOP
DBMS_OUTPUT.PUT_LINE('Before Issue - Unit 5 Status: '||r.Status);
END LOOP;

INSERT INTO ISSUE(Issue_ID,Request_ID,Unit_ID,Issue_Date)
VALUES(SEQ_ISSUE.NEXTVAL,9,5,SYSDATE);

COMMIT;

FOR r IN(SELECT Status FROM BLOOD_UNIT WHERE Unit_ID=5) LOOP
DBMS_OUTPUT.PUT_LINE('After Issue - Unit 5 Status: '||r.Status);
END LOOP;
END;
/

DECLARE
CURSOR CUR_BLOOD_AVAILABILITY IS
SELECT Blood_Group,
COUNT(*) Total,
SUM(CASE WHEN Status='Available' THEN 1 ELSE 0 END) Available,
SUM(CASE WHEN Status='Issued' THEN 1 ELSE 0 END) Issued,
SUM(CASE WHEN Status='Expired' THEN 1 ELSE 0 END) Expired,
SUM(CASE WHEN Status='Quarantine' THEN 1 ELSE 0 END) Quarantine
FROM BLOOD_UNIT
GROUP BY Blood_Group
ORDER BY Blood_Group;

v_bg BLOOD_UNIT.Blood_Group%TYPE;
v_total NUMBER;
v_available NUMBER;
v_issued NUMBER;
v_expired NUMBER;
v_quarantine NUMBER;
v_critical_flag VARCHAR2(15);

CURSOR CUR_RECENT_DONORS(p_days NUMBER) IS
SELECT D.Name,D.Blood_Group,BU.Collection_Date
FROM DONOR D
JOIN BLOOD_UNIT BU ON D.Donor_ID=BU.Donor_ID
WHERE BU.Collection_Date>=SYSDATE-p_days
ORDER BY BU.Collection_Date DESC;

BEGIN
DBMS_OUTPUT.PUT_LINE('==============================================');
DBMS_OUTPUT.PUT_LINE('BLOOD BANK — INVENTORY REPORT');
DBMS_OUTPUT.PUT_LINE('==============================================');
DBMS_OUTPUT.PUT_LINE(RPAD('Blood Grp',10)||RPAD('Total',8)||RPAD('Avail',8)||RPAD('Issued',8)||RPAD('Expired',9)||RPAD('Quarant.',9)||'Alert');
DBMS_OUTPUT.PUT_LINE('----------------------------------------------');

OPEN CUR_BLOOD_AVAILABILITY;

LOOP
FETCH CUR_BLOOD_AVAILABILITY INTO v_bg,v_total,v_available,v_issued,v_expired,v_quarantine;
EXIT WHEN CUR_BLOOD_AVAILABILITY%NOTFOUND;

IF v_available<2 THEN
v_critical_flag:='*** CRITICAL ***';
ELSE
v_critical_flag:='';
END IF;

DBMS_OUTPUT.PUT_LINE(RPAD(v_bg,10)||RPAD(v_total,8)||RPAD(v_available,8)||RPAD(v_issued,8)||RPAD(v_expired,9)||RPAD(v_quarantine,9)||v_critical_flag);
END LOOP;

CLOSE CUR_BLOOD_AVAILABILITY;

DBMS_OUTPUT.PUT_LINE('----------------------------------------------');
DBMS_OUTPUT.PUT_LINE('Rows processed: '||CUR_BLOOD_AVAILABILITY%ROWCOUNT);
DBMS_OUTPUT.PUT_LINE(' ');

DBMS_OUTPUT.PUT_LINE('=== RECENT DONATIONS (Last 90 Days) ===');

FOR rec IN CUR_RECENT_DONORS(90) LOOP
DBMS_OUTPUT.PUT_LINE(RPAD(rec.Name,25)||RPAD(rec.Blood_Group,8)||TO_CHAR(rec.Collection_Date,'DD-MON-YYYY'));
END LOOP;

EXCEPTION
WHEN OTHERS THEN
IF CUR_BLOOD_AVAILABILITY%ISOPEN THEN
CLOSE CUR_BLOOD_AVAILABILITY;
END IF;
DBMS_OUTPUT.PUT_LINE('[CURSOR ERROR] '||SQLERRM);
END;
/

DECLARE
v_count NUMBER;
v_unit_id NUMBER:=999;
v_bg VARCHAR2(5):='XY';
v_bg_count NUMBER;
e_invalid_bg EXCEPTION;
e_no_available EXCEPTION;
PRAGMA EXCEPTION_INIT(e_invalid_bg,-20001);
PRAGMA EXCEPTION_INIT(e_no_available,-20002);
BEGIN
DBMS_OUTPUT.PUT_LINE('=== EXCEPTION HANDLING DEMONSTRATIONS ===');

BEGIN
SELECT COUNT(*) INTO v_count
FROM BLOOD_UNIT
WHERE Unit_ID=v_unit_id;

IF v_count=0 THEN
RAISE NO_DATA_FOUND;
END IF;

DBMS_OUTPUT.PUT_LINE('Unit found: '||v_unit_id);
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('[EXCEPTION: NO_DATA_FOUND] Blood Unit with ID '||v_unit_id||' does not exist.');
END;

BEGIN
SELECT COUNT(*) INTO v_bg_count
FROM DUAL
WHERE v_bg IN('A+','A-','B+','B-','AB+','AB-','O+','O-');

IF v_bg_count=0 THEN
RAISE_APPLICATION_ERROR(-20001,'Invalid blood group specified: '||v_bg);
END IF;
EXCEPTION
WHEN e_invalid_bg THEN
DBMS_OUTPUT.PUT_LINE('[EXCEPTION: INVALID_BLOOD_GROUP] '||SQLERRM);
END;

BEGIN
SELECT COUNT(*) INTO v_count
FROM BLOOD_UNIT
WHERE Blood_Group='AB-'
AND Status='Available';

IF v_count=0 THEN
RAISE_APPLICATION_ERROR(-20002,'No available units of blood group AB-');
END IF;

DBMS_OUTPUT.PUT_LINE('AB- units available: '||v_count);
EXCEPTION
WHEN e_no_available THEN
DBMS_OUTPUT.PUT_LINE('[EXCEPTION: NO_AVAILABLE_UNITS] '||SQLERRM);
END;

BEGIN
DECLARE
v_name VARCHAR2(100);
BEGIN
SELECT Name INTO v_name
FROM DONOR
WHERE Blood_Group='B+';
EXCEPTION
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('[EXCEPTION: TOO_MANY_ROWS] Multiple B+ donors found. Use a cursor instead.');
END;
END;

BEGIN
DECLARE
v_num NUMBER;
BEGIN
v_num:=TO_NUMBER('NOT_A_NUMBER');
EXCEPTION
WHEN VALUE_ERROR THEN
DBMS_OUTPUT.PUT_LINE('[EXCEPTION: VALUE_ERROR] Invalid numeric conversion attempted.');
END;
END;

DBMS_OUTPUT.PUT_LINE('=== Exception handling demo complete ===');
END;
/