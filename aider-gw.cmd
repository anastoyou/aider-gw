@echo off
rem Lets you type "aider-gw" in cmd or PowerShell. Runs aider-gw.ps1 from this folder.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0aider-gw.ps1" %*
