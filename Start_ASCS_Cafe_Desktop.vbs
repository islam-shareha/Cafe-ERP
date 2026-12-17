Set WshShell = CreateObject("WScript.Shell")
Set FSO = CreateObject("Scripting.FileSystemObject")

baseDir = FSO.GetParentFolderName(WScript.ScriptFullName)
backendDir = baseDir & "\Backend"
desktopDir = baseDir & "\DesktopApp"

' Open visible CMD window in Backend folder with PostgreSQL, Server, and Links
WshShell.CurrentDirectory = backendDir
serverCmd = "cmd /k title ASCS Cafe Server & net start postgresql-x64-18 >nul 2>&1 & (netstat -ano | findstr /R "":3000.*LISTENING"" >nul 2>&1 && (echo. & echo ======================================================================== & echo ASCS Cafe Server is already running! & echo ------------------------------------------------------------------------ & echo 1. POS / Cashier System:  http://localhost:3000/ & echo 2. Super Admin Portal:    http://localhost:3000/super-admin & echo 3. Customer QR Menu:      http://localhost:3000/menu & echo 4. Print Table QR Stand:  http://localhost:3000/qr & echo ======================================================================== & echo.) || node server.js)"
WshShell.Run serverCmd, 1, False

' Launch Desktop App
WScript.Sleep 1500
WshShell.CurrentDirectory = desktopDir
WshShell.Run "cmd /c npx electron .", 0, False
