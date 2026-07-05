@echo off
setlocal

set "OSS_CAD_ROOT=D:\oss-cad-suite\oss-cad-suite"
if exist "%OSS_CAD_ROOT%\bin\iverilog.exe" (
    set "PATH=%OSS_CAD_ROOT%\bin;%OSS_CAD_ROOT%\lib;%PATH%"
)

set "OUT=pl_sim.out"
set "VCD=pl_sid_sort.vcd"
set "IMEM=rv32_sid_sort_sim.dat"

echo [INFO] Building %OUT% ...
iverilog -I . -s pl_final_tb -o pl_sim.out ^
    alu.v ^
    ctrl.v ^
    dm.v ^
    EXT.v ^
    hazard.v ^
    im.v ^
    RF.v ^
    SCCPU.v ^
    plcomp.v ^
    pl_final_tb.v

if errorlevel 1 (
    echo [ERROR] Build failed.
    exit /b 1
)

echo [INFO] Running simulation ...
vvp %OUT% +IMEM=%IMEM% +CYCLES=500

if exist "%VCD%" (
    echo [OK] Waveform generated: %VCD%
)

echo [OK] Done.