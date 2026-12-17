@echo off
chcp 65001 >nul
title ASCS Cafe - Kitchen Direct Print Agent
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Please install Node.js LTS from https://nodejs.org
  pause
  exit /b 1
)
if not exist "print-agent.config.json" (
  echo [ERROR] print-agent.config.json not found!
  echo Copy print-agent.config.example.json to print-agent.config.json and put serverUrl and printKey.
  pause
  exit /b 1
)
node kitchen-print-agent.mjs
pause
