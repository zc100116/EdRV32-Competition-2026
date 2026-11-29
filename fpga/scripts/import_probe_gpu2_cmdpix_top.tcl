# File: import_probe_gpu2_cmdpix_top.tcl
# IPs: ip_ram_gpu2_queue, ip_ram_gpu2_tile18, ip_lutram_gpu2_pixel32.
# Creation: fpga/ip/ip_{ram_gpu2_queue,ram_gpu2_tile18,lutram_gpu2_pixel32}.md.
# Default instances: 28 native APM, 5 tile18, 3 queue16x32, 13 pixel32x32.
# APM configuration: fpga/ip/ip_apm_gpu2_pixel.md.
# Run in the PDS Tcl console from the FPGA project directory EdRV32-FPGA/<project>.
# APM primitives come from the PG2L200H device library.
set edrv32_repo [file normalize ../../EdRV32-Competition-2026]
puts "edrv32: repo $edrv32_repo"
set edrv32_top edrv32_fpga_probe_gpu2_cmdpix_top
# PDS adds the project directory; pass only the repository header directory.
set edrv32_include_dirs [file join $edrv32_repo rtl include]
puts "edrv32: include $edrv32_include_dirs"
set edrv32_defines [list FPGA_MODE]

# Expand a filelist: "-f x.f" recurses, "+incdir+" lines are covered by
# edrv32_include_dirs, other lines are source paths relative to the list's directory.
proc edrv32_filelist {path} {
    set dir [file dirname $path]
    set fh [open $path r]
    set lines [split [read $fh] "\n"]
    close $fh
    set files {}
    foreach line $lines {
        set line [string trim $line]
        if {$line eq "" || [string match "+incdir+*" $line]} {
            continue
        }
        if {[string match "-f *" $line]} {
            set sub [string trim [string range $line 3 end]]
            set files [concat $files [edrv32_filelist [file join $dir $sub]]]
        } else {
            lappend files [file normalize [file join $dir $line]]
        }
    }
    return $files
}

set edrv32_sources [edrv32_filelist [file join $edrv32_repo rtl filelists gpu2_probe_cmdpix.f]]

foreach f $edrv32_sources {
    add_design $f
}
add_constraint [file join $edrv32_repo fpga constraints edrv32_fpga_probe_gpu2_cmdpix_top.fdc]

compile \
    -top_module $edrv32_top \
    -include_path $edrv32_include_dirs \
    -compiler_directives $edrv32_defines

puts "edrv32: added [llength $edrv32_sources] sources from $edrv32_repo"
puts "edrv32: top $edrv32_top, include path $edrv32_include_dirs, defines $edrv32_defines"
