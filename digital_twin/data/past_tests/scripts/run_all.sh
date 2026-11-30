#!/usr/bin/env bash
# Rebuild everything in data/past_tests from the read-only sources (Git Bash).
# 1) copy the recorded edit/compile/upload commands verbatim out of the transcripts
# 2) replay the edits on the Desktop backups in a scratch folder (byte-exact rebuilds)
# 3) independent checks (printed grep lines, the compiler's own source copies, upload results)
# 4) tables, pinned copies (new files only), constants, direct traces
# Nothing here touches alzona-final, the backups, COM ports, the Arduino IDE or MATLAB.
set -e
cd "$(dirname "$0")"
SCR="${1:?usage: run_all.sh <scratch folder for the replay>}"
E=../evidence/edit_commands
mkdir -p "$E" "$SCR"
d() { python -I dump_call.py "$1" "$2" "$E/$3" --match "$4" ${5:+--field $5}; }
d 3af6a22f 30891 e01a_3af6a22f_L30891_edit_mano_climb_fix.py "goToAngle refuses" content
d 3af6a22f 30891 e01b_3af6a22f_L30891_run.sh "edit_mano_climb_fix" command
d 3af6a22f 30895 e01c_3af6a22f_L30895_compile_pr_build32.ps1 "pr_build32" command
d db17c728 505 e02a_db17c728_L505_edit_mano_wrist.py "Mano wrist" content
d db17c728 504 e02b_db17c728_L504_backup.sh "v13_before_wrist" command
d db17c728 517 e02c_db17c728_L517_run.sh "edit_mano_wrist" command
d db17c728 518 e02d_db17c728_L518_compile_pr_build33.ps1 "pr_build33" command
d db17c728 699 e03a_db17c728_L699_backup.sh "before_second_check_fixes" command
d db17c728 718 e03b_db17c728_L718_edit_second_check.py "second check" content
d db17c728 718 e03c_db17c728_L718_run.sh "edit_second_check" command
d db17c728 722 e03d_db17c728_L722_compile_pr_build34.ps1 "pr_build34" command
d db17c728 835 e04a_db17c728_L835_edit_normal_range.sh "edit_normal_range" command
d db17c728 848 e04b_db17c728_L848_compile_pr_build35.ps1 "pr_build35" command
d db17c728 889 e05a_db17c728_L889_edit_left_pins.sh "edit_left_pins" command
d db17c728 902 e05b_db17c728_L902_robotjsx.sh "python" command
d db17c728 903 e05c_db17c728_L903_compile_pr_build36.ps1 "pr_build36" command
d db17c728 967 e06a_db17c728_L967_elbow_on.sh "v16_elbow_off" command
d db17c728 968 e06b_db17c728_L968_compile_pr_build37.ps1 "pr_build37" command
i=7
for L in 10514 10614 10681 10734 10887 10923 10987 11033 11096 11145 11184 11221 11260 11265 11310 11367 11742 11861; do
  d 05e46c7f $L "$(printf 'e%02d' $i)_05e46c7f_L${L}.sh" "wro_puertorico" command; i=$((i+1)); done
d ea423d5e 154 e25_ea423d5e_L154_wrist120.sh "before_wrist120" command
d ea423d5e 167 e25b_ea423d5e_L167_compile_wrist120.sh "build_wrist120" command
d ea423d5e 244 e26_ea423d5e_L244_wrist150_compile.sh "before_wrist150" command
d ea423d5e 321 e27_ea423d5e_L321_climb5x5_compile.sh "before_climb_5x5" command
for L in 10536 10631 10698 10750 10891 10952 11004 11050 11112 11161 11200 11237 11282 11327 11384 11745; do
  d 05e46c7f $L "u_05e46c7f_L${L}_upload.ps1" "upload" command; done
d ea423d5e 203 u_ea423d5e_L203_upload_wrist120.sh "upload" command
d ea423d5e 264 u_ea423d5e_L264_upload_wrist150.sh "upload" command
d ea423d5e 346 u_ea423d5e_L346_upload_climb5x5.sh "upload" command

python -I replay_edits.py "$SCR"
python -I verify_grep_lines.py "$SCR"
python -I verify_uploads.py > ../evidence/upload_results.txt
python -I build_tables.py "$SCR" --pin
python -I extract_constants.py
python -I extract_direct_traces.py
# the compiler-copy check (26 Nov build folders) is recorded in ../evidence/compiler_source_copies_26nov.txt (check_inocpp.py)
