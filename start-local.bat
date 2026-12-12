@echo off
title sup Server (Local + Render Ready)
cd /d "%~dp0server"
echo ==========================================
echo   Starting sup Anonymous Q&A Server...
echo   Web Landing: http://localhost:3000
echo   Web App:     http://localhost:3000/app
echo   Admin Panel: http://localhost:3000/admin
echo   Admin Login: 1 / 123112233
echo ==========================================
npm start
pause
