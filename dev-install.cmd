@echo off
rem Copies the working copy into the game's AddOns folder for testing. Then /reload in game.
set "DEST=C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\WarlockForever"
if not exist "%DEST%" mkdir "%DEST%"
copy /Y "%~dp0WarlockForever.toc" "%DEST%\" >nul
copy /Y "%~dp0WarlockForever.lua" "%DEST%\" >nul
copy /Y "%~dp0Bindings.xml" "%DEST%\" >nul
if not exist "%DEST%\Media" mkdir "%DEST%\Media"
copy /Y "%~dp0Media\*.tga" "%DEST%\Media\" >nul
echo Installed to %DEST%. Type /reload in game.
