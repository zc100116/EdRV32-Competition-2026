$env:PATH='G:/Program/pango/PDS_2022.2-SP6.1/bin;'+$env:PATH
Set-Location G:/orca/p183/EdRV32-FPGA/gpu2_geom
& pds_shell.exe -file run_geom.tcl -work_dir G:/orca/p183/EdRV32-FPGA/gpu2_geom -project_name gpu2_geom 2>&1 | ForEach-Object { ('[{0:yyyy-MM-dd HH:mm:ss}] {1}' -f (Get-Date), $_) | Out-File run_geom.log -Append -Encoding utf8 }
