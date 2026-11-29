@echo off
chcp 65001 > nul
setlocal EnableDelayedExpansion
REM Water Smart Bill - One-click Docker Desktop Local Startup & Smoke Test (Windows)
REM Usage:
REM   test-docker-local.bat           (Start/update stack + verify DB migrations & API smoke tests)
REM   test-docker-local.bat rebuild   (Clean volumes, rebuild --no-cache, start + verify)
cd /d "%~dp0"

set MODE=%1
if "%MODE%"=="" set MODE=up
if not defined POSTGRES_USER set POSTGRES_USER=water
if not defined POSTGRES_DB set POSTGRES_DB=water_smart_bill
set API_BASE=http://localhost:8080
set WEB_BASE=http://localhost

echo ============================================================
echo   Water Smart Bill - Local Docker Startup ^& Verification
echo ============================================================

REM 1) Start full stack via docker-up.bat
if /i "%MODE%"=="rebuild" (
    call docker-up.bat rebuild
) else (
    call docker-up.bat up
)
if errorlevel 1 goto :fail

REM 2) Wait for Backend /healthz
echo.
echo [1/3] Waiting for Backend API (%API_BASE%/healthz)...
set READY=0
for /L %%i in (1,1,30) do (
    curl -fsS %API_BASE%/healthz >nul 2>&1
    if not errorlevel 1 (
        set READY=1
        goto :api_ready
    )
    timeout /t 2 /nobreak >nul
)
:api_ready
if not "%READY%"=="1" (
    echo [FAIL] Backend did not become healthy in time. Run: docker-up.bat logs
    goto :fail
)
echo [PASS] Backend /healthz is OK

REM 3) Verify PostgreSQL migrations & new tables (000004 - 000007)
echo.
echo [2/3] Verifying PostgreSQL tables (000001 - 000007)...
for %%T in (tw_meter_routes payment_batches debt_notices incidents) do (
    set TBL_FOUND=
    for /f "usebackq tokens=*" %%R in (`docker exec water-postgres psql -U %POSTGRES_USER% -d %POSTGRES_DB% -tAc "SELECT to_regclass('public.%%T');" 2^>nul`) do set TBL_FOUND=%%R
    if /i not "!TBL_FOUND!"=="%%T" (
        echo [FAIL] Missing table: %%T
        goto :fail
    )
    echo   [PASS] Table exists: %%T
)

REM 4) Smoke-test Gateway & Backend endpoints
echo.
echo [3/3] Running HTTP smoke tests...
call :check_status "Gateway Web UI" "%WEB_BASE%/" 200 ""
if errorlevel 1 goto :fail
call :check_status "Backend Healthz" "%API_BASE%/healthz" 200 ""
if errorlevel 1 goto :fail
call :check_status "Protected route rejects unauth" "%API_BASE%/api/v1/tabwater/meter-routes" 401 ""
if errorlevel 1 goto :fail
call :check_status "Admin Meter Routes" "%API_BASE%/api/v1/tabwater/meter-routes" 200 "Bearer demo-jwt-role-admin-smoke"
if errorlevel 1 goto :fail
call :check_status "Staff Readings Status" "%API_BASE%/api/v1/tabwater/readings?status=pending" 200 "Bearer demo-jwt-role-tabwater_staff-smoke"
if errorlevel 1 goto :fail
call :check_status "Admin Debt Notices" "%API_BASE%/api/v1/debt-notices" 200 "Bearer demo-jwt-role-admin-smoke"
if errorlevel 1 goto :fail
call :check_status "Finance Collection Report (date range)" "%API_BASE%/api/v1/tabwater/reports/collections?from=2026-01-01&to=2026-12-31" 200 "Bearer demo-jwt-role-finance_staff-smoke"
if errorlevel 1 goto :fail
call :check_status "Staff Incidents List" "%API_BASE%/api/v1/incidents" 200 "Bearer demo-jwt-role-tabwater_staff-smoke"
if errorlevel 1 goto :fail

echo.
echo ============================================================
echo   [ALL PASS] ระบบพร้อมทดสอบแล้ว!
echo   - Web App:        %WEB_BASE%
echo   - Backend API:    %API_BASE%
echo   - Swagger UI:     %API_BASE%/swagger/index.html
echo   - Keycloak Admin: http://localhost:8081 (admin / admin)
echo ============================================================
pause
exit /b 0

:check_status
set LABEL=%~1
set URL=%~2
set EXPECTED=%~3
set AUTH=%~4
set CODE=
if "%AUTH%"=="" (
    for /f "usebackq tokens=*" %%C in (`curl -s -o nul -w "%%{http_code}" "%URL%"`) do set CODE=%%C
) else (
    for /f "usebackq tokens=*" %%C in (`curl -s -o nul -w "%%{http_code}" -H "Authorization: %AUTH%" "%URL%"`) do set CODE=%%C
)
if not "%CODE%"=="%EXPECTED%" (
    echo   [FAIL] %LABEL% (%URL%) -^> HTTP %CODE% (expected %EXPECTED%)
    exit /b 1
)
echo   [PASS] %LABEL% -^> HTTP %CODE%
exit /b 0

:fail
echo.
echo [X] Verification failed. Check logs with: docker-up.bat logs
pause
exit /b 1
