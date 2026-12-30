/*
 * virtuoso_mos_region_report_ui.il  (UI Button & Menu Integrated Edition)
 *
 * Usage in Virtuoso CIW (or ~/.cdsinit):
 *   load("/path/to/virtuoso-mos-region-report/versions/ui/virtuoso_mos_region_report_ui.il")
 *
 * Features:
 *   - Auto-installs independent per-window "MOS" toolbar buttons on Maestro,
 *     ADE XL, ADE L, and Schematic (top & sub-block) windows.
 *   - Adds "MOS DC Region Report" to ADE XL / Maestro Data View -> History
 *     right-click context menu.
 *   - Includes adaptive responsive report window (filters, sorting, history
 *     switcher, minimize/maximize/restore, cross-hierarchy highlight).
 *   - Uses signal-safe ipcBeginProcess/ipcWait and local Linux script mirror.
 */

/* Persistent handles for the modeless report form.  Do not overwrite these
 * on a SKILL reload: the native form can remain mapped while the source file
 * is reloaded, and clearing the handles disconnects its buttons from the
 * selected table row. */
unless(boundp('VBRMOSRegionReportForm) VBRMOSRegionReportForm = nil)
unless(boundp('VBRMOSRegionHelpForm) VBRMOSRegionHelpForm = nil)
VBRMOSRegionHelpTextField = nil
unless(boundp('VBRMOSRegionHelpProc) VBRMOSRegionHelpProc = nil)
unless(boundp('VBRMOSRegionHelpLang) VBRMOSRegionHelpLang = "zh")
unless(boundp('VBRMOSRegionHelpTopic) VBRMOSRegionHelpTopic = "guide")
unless(boundp('VBRMOSRegionReportFilterForm) VBRMOSRegionReportFilterForm = nil)
unless(boundp('VBRMOSRegionReportTable) VBRMOSRegionReportTable = nil)
unless(boundp('VBRMOSRegionReportRows) VBRMOSRegionReportRows = nil)
unless(boundp('VBRMOSRegionReportAllRows) VBRMOSRegionReportAllRows = nil)
unless(boundp('VBRMOSRegionReportSelectedRow) VBRMOSRegionReportSelectedRow = nil)
VBRMOSRegionReportCornerField = nil
VBRMOSRegionReportStatusField = nil
VBRMOSRegionReportHierarchyField = nil
VBRMOSRegionReportExcludeField = nil
VBRMOSRegionReportRuleField = nil
VBRMOSRegionReportOpField = nil
VBRMOSRegionReportMarginField = nil
VBRMOSRegionReportExprField = nil
VBRMOSRegionReportModelField = nil
VBRMOSRegionReportRegionField = nil
VBRMOSRegionReportSummaryLabel = nil
unless(boundp('VBRMOSRegionReportMarginRule) VBRMOSRegionReportMarginRule = "|Vds|-|Vdsat|(V)")
unless(boundp('VBRMOSRegionReportMarginOp) VBRMOSRegionReportMarginOp = "<")
unless(boundp('VBRMOSRegionReportMarginMV) VBRMOSRegionReportMarginMV = 0.05)
unless(boundp('VBRMOSRegionReportMarginExpr) VBRMOSRegionReportMarginExpr = "")
VBRMOSRegionReportMarginErr = nil
VBRMOSRegionSuppressFilterCB = nil
VBRMOSRegionReportScopeField = nil
VBRMOSRegionReportCellField = nil
VBRMOSRegionReportCellModeField = nil
VBRMOSRegionReportSortButtons = nil
VBRMOSRegionReportSortColumn = nil
VBRMOSRegionReportSortAscending = t
unless(boundp('VBRMOSRegionToolbar) VBRMOSRegionToolbar = nil)
unless(boundp('VBRMOSRegionToolbarAction) VBRMOSRegionToolbarAction = nil)
unless(boundp('VBRMOSRegionToolbarIcon) VBRMOSRegionToolbarIcon = nil)
unless(boundp('VBRMOSRegionToolbarWatchArmed) VBRMOSRegionToolbarWatchArmed = nil)
unless(boundp('VBRMOSRegionToolbarByWin) VBRMOSRegionToolbarByWin = nil)
unless(boundp('VBRMOSRegionActiveSession) VBRMOSRegionActiveSession = nil)
unless(boundp('VBRMOSRegionActiveHistory) VBRMOSRegionActiveHistory = nil)
unless(boundp('VBRMOSRegionActiveHistories) VBRMOSRegionActiveHistories = nil)
unless(boundp('VBRMOSRegionActiveTestbench) VBRMOSRegionActiveTestbench = nil)
unless(boundp('VBRMOSRegionActiveSourceLabel) VBRMOSRegionActiveSourceLabel = nil)
VBRMOSRegionReportHistoryField = nil
VBRMOSRegionToolbarWindows = nil
VBRMOSRegionPopupOutDir = nil
VBRMOSRegionPopupShown = nil
VBRMOSRegionReportMinimized = nil
unless(boundp('VBRMOSRegionLoadedFile) VBRMOSRegionLoadedFile = nil)
unless(boundp('VBRMOSRegionPackageDir) VBRMOSRegionPackageDir = nil)

/* Test real open() readability (not only stat/isFile), because Docker Desktop
 * FUSE mounts can return a cached stat() entry while open() fails with ENOENT.
 * If open() fails on a path, refresh its parent directory via getDirFiles()
 * once before giving up and moving to the next candidate. */
procedure(VBRMOSRegionParentDir(path)
  let((isAbs parts rev)
    when(and(stringp(path) strlen(path) > 0)
      isAbs = equal(substring(path 1 1) "/")
      parts = parseString(path "/")
      when(length(parts) >= 2
        rev = reverse(cdr(reverse(parts)))
        if(isAbs
          strcat("/" buildString(rev "/"))
          buildString(rev "/")
        )
      )
    )
  )
)

procedure(VBRMOSRegionFileReadableP(path)
  let((port parent)
    if(not(stringp(path))
      nil
      progn(
        port = car(errset(infile(path) nil))
        when(port
          close(port)
        )
        if(port
          t
          progn(
            parent = VBRMOSRegionParentDir(path)
            when(and(parent isDir(parent))
              errset(getDirFiles(parent) nil)
              port = car(errset(infile(path) nil))
              when(port
                close(port)
              )
            )
            not(null(port))
          )
        )
      )
    )
  )
)

procedure(VBRMOSRegionFindReadableFile(candidates)
  let((found)
    found = nil
    foreach(p candidates
      when(and(null(found) stringp(p) strlen(p) > 0 VBRMOSRegionFileReadableP(p))
        found = p
      )
    )
    found
  )
)

/* Resolve the exact file path currently being load()-ed so relative paths to
 * scripts/, assets/, and HELP_CN.md automatically follow wherever the package
 * directory is unpacked or moved. */
procedure(VBRMOSRegionResolveLoadedFile()
  let((raw clean spath cand found)
    raw = when(and(boundp('piport) portp(piport) isCallable('get_filename))
            car(errset(get_filename(piport) nil)))
    when(and(stringp(raw) strlen(raw) > 0)
      when(and(strlen(raw) >= 2 equal(substring(raw 1 1) "\""))
        raw = substring(raw 2 strlen(raw) - 2)
      )
      unless(or(equal(raw "stdin") equal(raw "*stdin*") equal(raw "nil"))
        clean = or(car(errset(simplifyFilename(raw) nil)) raw)
        if(VBRMOSRegionFileReadableP(clean)
          found = clean
          progn(
            when(isCallable('getSkillPath)
              spath = car(errset(getSkillPath() nil))
              when(listp(spath)
                foreach(d spath
                  when(and(null(found) stringp(d) strlen(d) > 0)
                    cand = or(car(errset(simplifyFilename(strcat(d "/" raw)) nil))
                              strcat(d "/" raw))
                    when(VBRMOSRegionFileReadableP(cand)
                      found = cand
                    )
                  )
                )
              )
            )
            unless(found found = clean)
          )
        )
      )
    )
    found
  )
)

procedure(VBRMOSRegionDetectPackageDir(loadedFile)
  let((d0 d1 d2 d3 found)
    when(and(stringp(loadedFile) strlen(loadedFile) > 0)
      d0 = VBRMOSRegionParentDir(loadedFile)
      d1 = when(d0 VBRMOSRegionParentDir(d0))
      d2 = when(d1 VBRMOSRegionParentDir(d1))
      d3 = when(d2 VBRMOSRegionParentDir(d2))
      foreach(cand list(d0 d1 d2 d3)
        when(and(null(found) stringp(cand) strlen(cand) > 0
                 or(VBRMOSRegionFileReadableP(strcat(cand "/scripts/report_mos_regions.py"))
                    VBRMOSRegionFileReadableP(strcat(cand "/HELP_CN.md"))
                    VBRMOSRegionFileReadableP(strcat(cand "/assets/mos_region.xpm"))))
          found = cand
        )
      )
      or(found d2 d0)
    )
  )
)

procedure(VBRMOSRegionSetPackageDir(dir)
  let((clean)
    when(and(stringp(dir) strlen(dir) > 0)
      clean = or(car(errset(simplifyFilename(dir) nil)) dir)
      VBRMOSRegionPackageDir = clean
      printf("[MOS region report] package dir set to: %s\n" clean)
      clean
    )
  )
)

procedure(VBRMOSRegionCandidateDirs()
  let((envDir homeDir cwd dirs)
    envDir = getShellEnvVar("VBR_MOS_REGION_SKILL_DIR")
    homeDir = or(car(errset(simplifyFilename("~/.vbr_mos_region_report") nil))
                 strcat(or(getShellEnvVar("HOME") "/tmp") "/.vbr_mos_region_report"))
    cwd = car(errset(getWorkingDir() nil))
    dirs = nil
    /* Priority:
     * 1. Explicit $VBR_MOS_REGION_SKILL_DIR override (if set)
     * 2. Auto-detected package root relative to loaded .il file
     * 3. Current working directory
     * 4. Optional ~/.vbr_mos_region_report mirror fallback */
    foreach(d list(
              when(and(stringp(envDir) strlen(envDir) > 0)
                or(car(errset(simplifyFilename(envDir) nil)) envDir))
              VBRMOSRegionPackageDir
              cwd
              homeDir
            )
      when(and(stringp(d) strlen(d) > 0 not(member(d dirs)))
        dirs = append1(dirs d)
      )
    )
    dirs
  )
)

procedure(VBRMOSRegionGetPythonCmd()
  let((envPy)
    envPy = getShellEnvVar("VBR_MOS_REGION_PYTHON")
    if(and(stringp(envPy) strlen(envPy) > 0)
      envPy
      "python3"
    )
  )
)

procedure(VBRMOSRegionGetScriptPath(@optional (scriptName "report_mos_regions.py"))
  let((dirs candidates fallbackBase)
    dirs = VBRMOSRegionCandidateDirs()
    candidates = nil
    foreach(d dirs
      candidates = append1(candidates strcat(d "/scripts/" scriptName))
      candidates = append1(candidates strcat(d "/" scriptName))
    )
    fallbackBase = or(VBRMOSRegionPackageDir car(dirs) ".")
    or(VBRMOSRegionFindReadableFile(candidates)
       strcat(fallbackBase "/scripts/" scriptName))
  )
)

procedure(VBRMOSRegionCheckScriptReadable(script scriptName)
  if(and(stringp(script) VBRMOSRegionFileReadableP(script))
    t
    progn(
      warn("VBR MOS report: cannot find %s.\n  Resolved path : %L\n  Loaded .il    : %L\n  Package dir   : %L\n  Searched dirs : %L\n  Hint: keep scripts/ alongside versions/ or call VBRMOSRegionSetPackageDir(\"/path/to/pkg\").\n"
           scriptName script VBRMOSRegionLoadedFile VBRMOSRegionPackageDir
           VBRMOSRegionCandidateDirs())
      nil
    )
  )
)

procedure(VBRMOSRegionGetIconPath()
  let((dirs candidates)
    dirs = VBRMOSRegionCandidateDirs()
    candidates = nil
    foreach(d dirs
      candidates = append1(candidates strcat(d "/assets/mos_region.xpm"))
      candidates = append1(candidates strcat(d "/mos_region.xpm"))
    )
    VBRMOSRegionFindReadableFile(candidates)
  )
)

/* Update package root on every load() so moving the package directory works
 * immediately without editing any path or copying to ~/.vbr_mos_region_report. */
let((loaded)
  loaded = VBRMOSRegionResolveLoadedFile()
  when(and(stringp(loaded) strlen(loaded) > 0)
    VBRMOSRegionLoadedFile = loaded
    VBRMOSRegionPackageDir = VBRMOSRegionDetectPackageDir(loaded)
  )
)

procedure(VBRMOSRegionRunParserCmd(cmd outDir label)
  let((csvFile cid rc outText chunk)
    unless(isDir(outDir)
      if(isCallable('createDirHier)
        createDirHier(outDir)
        system(strcat("mkdir -p \"" outDir "\""))
      )
    )
    csvFile = strcat(outDir "/mos_regions.csv")
    when(isFile(csvFile) deleteFile(csvFile))
    printf("[MOS region report] %s\n" cmd)
    if(and(isCallable('ipcBeginProcess)
           isCallable('ipcWait)
           isCallable('ipcGetExitStatus))
      progn(
        /* Use Cadence's signal-safe IPC subprocess API rather than system(),
         * because Virtuoso's timer/SIGCHLD signals can interrupt system()
         * with EINTR (-1) before python3 finishes. Note: ipcBeginProcess
         * execs directly without a shell, so do not append shell redirection. */
        cid = ipcBeginProcess(cmd)
        outText = ""
        ipcWait(cid)
        when(isCallable('ipcReadProcess)
          chunk = car(errset(ipcReadProcess(cid 0) nil))
          while(and(stringp(chunk) strlen(chunk) > 0)
            outText = strcat(outText chunk)
            chunk = car(errset(ipcReadProcess(cid 0) nil))
          )
        )
        rc = ipcGetExitStatus(cid)
        when(or(not(equal(rc 0)) not(isFile(csvFile)))
          warn("VBR MOS report parser failed (status %L) for %s.\n%s\n"
               rc label outText)
          when(equal(rc 0) rc = 1)
        )
        rc
      )
      progn(
        rc = system(cmd)
        if(isFile(csvFile)
          0
          progn(
            warn("VBR MOS report parser failed (status %L) for %s.\n" rc label)
            if(equal(rc 0) 1 rc)
          )
        )
      )
    )
  )
)

procedure(VBRMOSRegionReport(dcopInfo outDir)
  prog((script pyCmd cmd rc)
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    unless(VBRMOSRegionCheckScriptReadable(script "report_mos_regions.py")
      return(nil)
    )
    unless(isFile(dcopInfo)
      error("VBRMOSRegionReport: dcOpInfo file not found: %s\n" dcopInfo)
    )
    unless(isDir(outDir)
      system(strcat("mkdir -p \"" outDir "\""))
    )
    pyCmd = VBRMOSRegionGetPythonCmd()
    cmd = sprintf(nil "%s \"%s\" \"%s\" -o \"%s\"" pyCmd script dcopInfo outDir)
    rc = VBRMOSRegionRunParserCmd(cmd outDir dcopInfo)
    printf("[MOS region report] CSV : %s/mos_regions.csv\n" outDir)
    printf("[MOS region report] JSON: %s/mos_regions.json\n" outDir)
    printf("[MOS region report] HTML: %s/mos_regions.html\n" outDir)
    printf("[MOS region report] Filter: HTML opens with region != 2 visible\n")
    return(rc == 0)
  )
)

procedure(VBRMOSRegionReportFromRun(runDir outDir)
  VBRMOSRegionReport(strcat(runDir "/run.raw/dcOpInfo.info") outDir)
)

procedure(VBRMOSRegionReportAuto(runRoot outDir)
  prog((script pyCmd cmd rc cv lib cell)
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    unless(VBRMOSRegionCheckScriptReadable(script "report_mos_regions.py")
      return(nil)
    )
    cv = geGetEditCellView()
    when(cv
      lib = cv~>libName
      cell = cv~>cellName
      printf("[MOS region report] current cellview: %s/%s/%s\n" lib cell cv~>viewName)
    )
    pyCmd = VBRMOSRegionGetPythonCmd()
    cmd = sprintf(nil "%s \"%s\" --run-root \"%s\" -o \"%s\"" pyCmd script runRoot outDir)
    printf("[MOS region report] selecting newest dcOpInfo.info under %s\n" runRoot)
    rc = VBRMOSRegionRunParserCmd(cmd outDir runRoot)
    printf("[MOS region report] report: %s/mos_regions.html\n" outDir)
    /* On a desktop VM, open the report in the default browser if available. */
    system(strcat("(xdg-open \"" outDir "/mos_regions.html\" >/dev/null 2>&1 || open \"" outDir "/mos_regions.html\" >/dev/null 2>&1) &"))
    return(rc == 0)
  )
)

/* Arm this once before starting ADE/Spectre DC.  The watcher ignores the
 * existing result and opens the report after a new dcOpInfo.info is stable. */
procedure(VBRMOSRegionReportWatch(runRoot outDir)
  prog((skillDir watcher pyCmd log cmd rc pidFile proc)
    watcher = VBRMOSRegionGetScriptPath("watch_dc_report.py")
    unless(VBRMOSRegionCheckScriptReadable(watcher "watch_dc_report.py")
      return(nil)
    )
    skillDir = or(VBRMOSRegionParentDir(VBRMOSRegionParentDir(watcher))
                  VBRMOSRegionPackageDir
                  car(VBRMOSRegionCandidateDirs()))
    pidFile = strcat(outDir "/.mos_region_watch.pid")
    log = strcat(outDir "/mos_region_watch.log")
    unless(isDir(outDir)
      system(strcat("mkdir -p \"" outDir "\""))
    )
    /* Remove only the previous summary marker.  The new DC run must create
     * a fresh summary before the native Virtuoso popup is shown. */
    system(strcat("rm -f \"" outDir "/mos_regions_summary.txt\""))
    pyCmd = VBRMOSRegionGetPythonCmd()
    cmd = sprintf(nil "%s \"%s\" --watch-root \"%s\" --out \"%s\" --skill-dir \"%s\" --pid-file \"%s\"" pyCmd watcher runRoot outDir skillDir pidFile)
    printf("[MOS region report] arming post-DC popup\n")
    printf("[MOS region report] log: %s\n" log)
    if(isCallable('ipcBeginProcess)
      progn(
        proc = ipcBeginProcess(cmd)
        printf("[MOS region report] watcher started with ipcBeginProcess\n")
        VBRMOSRegionReportPopupArm(outDir)
        return(t)
      )
      progn(
        rc = system(strcat("nohup " cmd " > \"" log "\" 2>&1 &"))
        when(rc != 0
          warn("VBRMOSRegionReportWatch: watcher launch returned status %L\n" rc)
        )
        return(rc == 0)
      )
    )
  )
)

/* Customizable saturation margin judgment engine.
 * Supports built-in preset rules (|Vds|-|Vdsat|(mV), |Vds|/|Vdsat|,
 * |Vds|-|Vov|(mV), |Vgs|-|Vth|(mV), gm/Id(1/V)), selectable operator
 * (<, <=, >, >=), custom threshold value, and safe Custom expressions
 * (numeric or boolean) evaluated against each device's DC operating point. */
procedure(VBRMOSRegionReportRealNumP(x)
  and(or(fixp(x) floatp(x))
      equal(x x)
      abs(x) < 1e300)
)

procedure(VBRMOSRegionReportSafeAtof(val @optional (fallback 0.0))
  let((trimmed parsed)
    trimmed = if(stringp(val) then buildString(parseString(val " \t\r\n") "") else "")
    if(strlen(trimmed) > 0
      progn(
        parsed = car(errset(atof(trimmed) nil))
        if(VBRMOSRegionReportRealNumP(parsed) then float(parsed) else float(fallback))
      )
      float(fallback)
    )
  )
)

procedure(VBRMOSRegionReportParseMarginMV(val fallback)
  VBRMOSRegionReportSafeAtof(val fallback)
)

/* Split a CSV line on ',' while preserving empty fields (unlike parseString).
 * Prevents column shifts on top-level MOS devices with empty hierarchy ("M1,,M1,..."). */
procedure(VBRMOSRegionReportSplitCSVLine(line)
  let((clean n i start ch out)
    clean = if(stringp(line) then line else "")
    while(and(strlen(clean) > 0
              or(equal(substring(clean strlen(clean) 1) "\n")
                 equal(substring(clean strlen(clean) 1) "\r")))
      clean = substring(clean 1 strlen(clean) - 1)
    )
    n = strlen(clean)
    out = nil
    start = 1
    for(i 1 n
      ch = substring(clean i 1)
      when(equal(ch ",")
        out = cons(if(i > start then substring(clean start i - start) else "") out)
        start = i + 1
      )
    )
    out = cons(if(start <= n then substring(clean start n - start + 1) else "") out)
    reverse(out)
  )
)

procedure(VBRMOSRegionReportCompare(metric op thresh)
  and(VBRMOSRegionReportRealNumP(metric) VBRMOSRegionReportRealNumP(thresh)
    cond(
      (equal(op "<")  metric < thresh)
      (equal(op "<=") metric <= thresh)
      (equal(op ">")  metric > thresh)
      (equal(op ">=") metric >= thresh)
      (t metric < thresh)
    )
  )
)

procedure(VBRMOSRegionReportNormalizeExpr(expr)
  let((s)
    s = if(stringp(expr) then strcat(" " lowerCase(expr) " ") else "")
    /* Protect logical OR '||' before translating '|x|' to 'abs(x)'. */
    rexCompile("||")
    while(rexExecute(s) s = rexReplace(s " __or__ " 0))
    rexCompile("|\\([^|][^|]*\\)|")
    while(rexExecute(s) s = rexReplace(s " abs(\\1) " 0))
    rexCompile("__or__")
    while(rexExecute(s) s = rexReplace(s " || " 0))
    rexCompile("[ \t]and[ \t]")
    while(rexExecute(s) s = rexReplace(s " && " 0))
    rexCompile("[ \t]or[ \t]")
    while(rexExecute(s) s = rexReplace(s " || " 0))
    rexCompile("[ \t]not[ \t]")
    while(rexExecute(s) s = rexReplace(s " ! " 0))
    rexCompile("([ \t]*not[ \t]")
    while(rexExecute(s) s = rexReplace(s "(! " 0))
    s
  )
)

/* Classify MOS polarity ("PMOS" or "NMOS") so all saturation margin checks
 * strictly respect Spectre's NMOS (+) vs PMOS (-) terminal voltage signs. */
procedure(VBRMOSRegionReportDetectMosType(model path vth vdsat ids)
  let((m parts leaf)
    m = lowerCase(if(stringp(model) then model else ""))
    parts = parseString(if(stringp(path) then path else "") ".")
    leaf = lowerCase(if(parts then car(last(parts)) else ""))
    cond(
      (or(nindex(m "pmos") nindex(m "pfet") nindex(m "pch")
          rexMatchp("^p[0-9_]" m)
          rexMatchp("^psvt" m) rexMatchp("^plvt" m) rexMatchp("^phvt" m)
          rexMatchp("^pulvt" m) rexMatchp("^prvt" m) rexMatchp("^pio" m)
          rexMatchp("^phv" m) rexMatchp("^plv" m) rexMatchp("^pcore" m))
        "PMOS"
      )
      (or(nindex(m "nmos") nindex(m "nfet") nindex(m "nch")
          rexMatchp("^n[0-9_]" m)
          rexMatchp("^nsvt" m) rexMatchp("^nlvt" m) rexMatchp("^nhvt" m)
          rexMatchp("^nulvt" m) rexMatchp("^nrvt" m) rexMatchp("^nio" m)
          rexMatchp("^nhv" m) rexMatchp("^nlv" m) rexMatchp("^ncore" m)
          rexMatchp("^nat" m))
        "NMOS"
      )
      (or(equal(leaf "mp") rexMatchp("^mp[0-9_]" leaf))
        "PMOS"
      )
      (or(equal(leaf "mn") rexMatchp("^mn[0-9_]" leaf))
        "NMOS"
      )
      (and(numberp(vth) abs(vth) > 1e-6)
        if(vth < 0.0 "PMOS" "NMOS")
      )
      (and(numberp(vdsat) abs(vdsat) > 1e-6)
        if(vdsat < 0.0 "PMOS" "NMOS")
      )
      (and(numberp(ids) abs(ids) > 1e-15)
        if(ids < 0.0 "PMOS" "NMOS")
      )
      (t "NMOS")
    )
  )
)

procedure(VBRMOSRegionReportSafeASTP(node)
  let((allowedOps allowedVars ok)
    allowedOps = '(plus difference times quotient expt minus abs min max sqrt
                   lessp leqp greaterp geqp equal nequal and or not null)
    allowedVars = '(vds vdsat vgs vth vov
                    vds_eff vdsat_eff vgs_eff vth_eff
                    pol sign nmos pmos is_nmos is_pmos
                    ids id gm gds gmoverid region
                    margin ratio thresh t nil)
    cond(
      (numberp(node) t)
      (symbolp(node) not(null(member(node allowedVars))))
      (listp(node)
        if(and(not(null(node)) member(car(node) allowedOps))
          progn(
            ok = t
            foreach(arg cdr(node)
              unless(VBRMOSRegionReportSafeASTP(arg)
                ok = nil
              )
            )
            ok
          )
          nil
        )
      )
      (t nil)
    )
  )
)

procedure(VBRMOSRegionReportCompileExpr(expr)
  let((norm parsed forms)
    norm = VBRMOSRegionReportNormalizeExpr(expr)
    if(equal(buildString(parseString(norm " \t\r\n") "") "")
      list(nil nil)
      progn(
        parsed = errset(linereadstring(norm) nil)
        forms = when(parsed car(parsed))
        if(and(listp(forms) equal(length(forms) 1) VBRMOSRegionReportSafeASTP(car(forms)))
          list(t car(forms))
          list(nil "err")
        )
      )
    )
  )
)

procedure(VBRMOSRegionReportEvalRowRule(row rule op thresh compiledAst)
  let((mosType pmos nmos is_pmos is_nmos pol sign reg ids id
       vgs vds vth vdsat vgs_eff vds_eff vth_eff vdsat_eff
       vov margin ratio gm gds gmoverid metric isWarn res val status)
    mosType = nth(4 row)
    pmos = equal(mosType "PMOS")
    nmos = not(pmos)
    is_pmos = if(pmos 1 0)
    is_nmos = if(nmos 1 0)
    pol = if(pmos -1.0 1.0)
    sign = pol
    reg = nth(5 row)
    ids = nth(7 row)
    id = ids
    vgs = float(nth(8 row))
    vds = float(nth(9 row))
    vth = float(nth(10 row))
    vdsat = float(nth(11 row))
    /* Unified absolute-value magnitudes: PMOS (negative Vds/Vdsat/Vgs/Vth) and
     * NMOS (positive) are screened uniformly under one warning rule. */
    vgs_eff = abs(vgs)
    vds_eff = abs(vds)
    vth_eff = abs(vth)
    vdsat_eff = abs(vdsat)
    gm = nth(12 row)
    gds = nth(13 row)
    gmoverid = abs(float(nth(14 row)))
    vov = vgs_eff - vth_eff
    margin = vds_eff - vdsat_eff
    ratio = if(vdsat_eff > 1e-12 then vds_eff / vdsat_eff else 999.0)
    metric = margin
    isWarn = nil
    cond(
      (or(equal(rule "|Vds|-|Vdsat|(V)") equal(rule "Vds-Vdsat(V)[N+/P-]") equal(rule "|Vds|-|Vdsat|(mV)"))
        metric = margin
        isWarn = VBRMOSRegionReportCompare(metric op thresh)
      )
      (or(equal(rule "|Vds|-|Vov|(V)") equal(rule "Vds-Vov(V)[N+/P-]") equal(rule "|Vds|-|Vov|(mV)"))
        metric = vds_eff - vov
        isWarn = VBRMOSRegionReportCompare(metric op thresh)
      )
      (or(equal(rule "|Vgs|-|Vth|(V)") equal(rule "Vgs-Vth(V)[N+/P-]") equal(rule "|Vgs|-|Vth|(mV)"))
        metric = vov
        isWarn = VBRMOSRegionReportCompare(metric op thresh)
      )
      (or(equal(rule "|Vds|/|Vdsat|") equal(rule "Vds/Vdsat[N+/P-]"))
        metric = ratio
        isWarn = VBRMOSRegionReportCompare(metric op thresh)
      )
      (equal(rule "gm/Id(1/V)")
        metric = gmoverid
        isWarn = VBRMOSRegionReportCompare(metric op thresh)
      )
      (equal(rule "Custom")
        when(compiledAst
          res = errset(eval(compiledAst) nil)
          when(res
            val = car(res)
            if(VBRMOSRegionReportRealNumP(val)
              progn(
                metric = float(val)
                isWarn = VBRMOSRegionReportCompare(metric op thresh)
              )
              if(or(equal(val t) null(val))
                progn(
                  metric = margin
                  isWarn = not(null(val))
                )
                progn(
                  metric = margin
                  isWarn = nil
                )
              )
            )
          )
        )
      )
      (t
        metric = margin
        isWarn = VBRMOSRegionReportCompare(metric op thresh)
      )
    )
    status = if(not(equal(reg 2)) "FLAG" if(isWarn "WARN" "OK"))
    list(status float(metric))
  )
)

procedure(VBRMOSRegionReportRuleDesc(rule op thresh expr @optional (errFlag nil))
  let((trimmed hasCmp)
    trimmed = if(stringp(expr) then buildString(parseString(expr "\r\n") "") else "")
    cond(
      (and(equal(rule "Custom") errFlag)
        "Custom [invalid expr]"
      )
      (and(equal(rule "Custom") strlen(buildString(parseString(trimmed " \t") "")) > 0)
        hasCmp = or(nindex(trimmed "<") nindex(trimmed ">")
                    nindex(trimmed "==") nindex(trimmed "!=")
                    nindex(trimmed "&&") nindex(trimmed "||")
                    nindex(lowerCase(trimmed) " and ")
                    nindex(lowerCase(trimmed) " or "))
        if(hasCmp
          sprintf(nil "Custom: %s" trimmed)
          sprintf(nil "Custom(%s) %s %.3e" trimmed op float(thresh))
        )
      )
      (t
        sprintf(nil "%s %s %.3e" rule op float(thresh))
      )
    )
  )
)

procedure(VBRMOSRegionReportRecomputeMargins(rows @optional (rule nil) (op nil) (thresh nil) (expr nil))
  let((rRule rOp rThresh rExpr compiled compiledAst out evalRes st met)
    rRule = if(stringp(rule) then rule else or(VBRMOSRegionReportMarginRule "|Vds|-|Vdsat|(V)"))
    rOp = if(stringp(op) then op else or(VBRMOSRegionReportMarginOp "<"))
    rThresh = if(numberp(thresh) then float(thresh)
                else if(numberp(VBRMOSRegionReportMarginMV) then float(VBRMOSRegionReportMarginMV) else 0.05))
    rExpr = if(stringp(expr) then expr else or(VBRMOSRegionReportMarginExpr ""))
    VBRMOSRegionReportMarginErr = nil
    compiledAst = nil
    when(equal(rRule "Custom")
      compiled = VBRMOSRegionReportCompileExpr(rExpr)
      if(car(compiled)
        compiledAst = cadr(compiled)
        when(cadr(compiled)
          VBRMOSRegionReportMarginErr = t
        )
      )
    )
    out = nil
    foreach(r rows
      evalRes = VBRMOSRegionReportEvalRowRule(r rRule rOp rThresh compiledAst)
      st = car(evalRes)
      met = cadr(evalRes)
      out = cons(list(st nth(1 r) nth(2 r) nth(3 r) nth(4 r) nth(5 r) met
                      nth(7 r) nth(8 r) nth(9 r) nth(10 r) nth(11 r)
                      nth(12 r) nth(13 r) nth(14 r)) out)
    )
    reverse(out)
  )
)

/* Read the CSV produced by report_mos_regions.py and build a native Virtuoso
 * report form.  All electrical columns use unified SI scientific notation and
 * every row carries NMOS/PMOS polarity for sign-aware saturation checks. */
procedure(VBRMOSRegionReportReadRows(csvFile)
  let((port line fields rows regInt idsVal vgsVal vdsVal vthVal vdsatVal
       mosType pol marginV corner csvType)
    rows = nil
    port = infile(csvFile)
    when(port
      gets(line port) /* header */
      while(gets(line port)
        fields = VBRMOSRegionReportSplitCSVLine(line)
        when(length(fields) >= 14
          regInt = atoi(nth(4 fields))
          unless(fixp(regInt) regInt = -1)
          idsVal = VBRMOSRegionReportSafeAtof(nth(5 fields) 0.0)
          vgsVal = VBRMOSRegionReportSafeAtof(nth(6 fields) 0.0)
          vdsVal = VBRMOSRegionReportSafeAtof(nth(7 fields) 0.0)
          vthVal = VBRMOSRegionReportSafeAtof(nth(9 fields) 0.0)
          vdsatVal = VBRMOSRegionReportSafeAtof(nth(10 fields) 0.0)
          csvType = if(length(fields) >= 18 then nth(17 fields) else "")
          mosType = if(or(equal(csvType "PMOS") equal(csvType "NMOS"))
                      csvType
                      VBRMOSRegionReportDetectMosType(nth(3 fields) nth(0 fields) vthVal vdsatVal idsVal))
          marginV = abs(vdsVal) - abs(vdsatVal)
          corner = if(and(length(fields) >= 15 strlen(nth(14 fields)) > 0)
                     nth(14 fields)
                     "nominal")
          rows = cons(list("OK" corner nth(0 fields) nth(3 fields) mosType regInt
                            marginV
                            idsVal vgsVal vdsVal vthVal vdsatVal
                            VBRMOSRegionReportSafeAtof(nth(11 fields) 0.0)
                            VBRMOSRegionReportSafeAtof(nth(12 fields) 0.0)
                            VBRMOSRegionReportSafeAtof(nth(13 fields) 0.0)) rows)
        )
      )
      close(port)
    )
    VBRMOSRegionReportRecomputeMargins(
      reverse(rows)
      VBRMOSRegionReportMarginRule
      VBRMOSRegionReportMarginOp
      VBRMOSRegionReportMarginMV
      VBRMOSRegionReportMarginExpr)
  )
)

procedure(VBRMOSRegionReportUniqueValues(rows index)
  let((out value)
    out = nil
    foreach(row rows
      value = nth(index row)
      unless(member(value out)
        out = cons(value out)
      )
    )
    reverse(out)
  )
)

procedure(VBRMOSRegionReportUniqueStrings(rows index)
  let((out value text)
    out = nil
    foreach(row rows
      value = nth(index row)
      /* Keep string values as-is.  %L adds quotes around hierarchy/model/
       * corner strings, which makes a clicked list item fail to match the
       * original row path.  Numeric values still use their printable form. */
      text = if(stringp(value) then value else sprintf(nil "%L" value))
      unless(member(text out)
        out = cons(text out)
      )
    )
    reverse(out)
  )
)

procedure(VBRMOSRegionReportTextContainsAny(text query)
  let((trimmed tokens matched lowText lowTok)
    trimmed = if(stringp(query) then query else "")
    tokens = parseString(trimmed ",; \t")
    if(null(tokens)
      nil
      progn(
        lowText = lowerCase(if(stringp(text) then text else sprintf(nil "%L" text)))
        matched = nil
        foreach(tok tokens
          lowTok = lowerCase(tok)
          when(and(strlen(lowTok) > 0 nindex(lowText lowTok))
            matched = t
          )
        )
        matched
      )
    )
  )
)

procedure(VBRMOSRegionReportTextMatches(text query)
  let((trimmed tokens)
    trimmed = if(stringp(query) then query else "")
    /* Empty include query matches all; non-empty matches if any token matches. */
    tokens = parseString(trimmed ",; \t")
    if(null(tokens)
      t
      VBRMOSRegionReportTextContainsAny(text query)
    )
  )
)

procedure(VBRMOSRegionReportRowMatches(row status hierarchy model region corner
                                       @optional (exclude "") (scope nil)
                                       (cellMode "All cells") (selectedCells nil))
  and(
    or(equal(status "") equal(status "All")
       and(equal(status "FLAG+WARN")
           or(equal(nth(0 row) "FLAG") equal(nth(0 row) "WARN")))
       equal(status nth(0 row)))
    or(equal(hierarchy "") VBRMOSRegionReportTextMatches(nth(2 row) hierarchy))
    or(equal(exclude "") not(VBRMOSRegionReportTextContainsAny(nth(2 row) exclude)))
    or(equal(model "") equal(model "All") equal(model nth(3 row)))
    or(equal(region "") equal(region "All") equal(region sprintf(nil "%L" nth(5 row))))
    or(equal(corner "All corners") equal(corner "") equal(corner "All")
       equal(corner nth(1 row)))
    or(equal(scope nil) equal(scope "")
       VBRMOSRegionReportTextMatches(nth(2 row) scope))
    or(equal(cellMode nil) equal(cellMode "All cells")
       and(equal(cellMode "Only selected")
           member(nth(2 row) selectedCells))
       and(equal(cellMode "Exclude selected")
           not(member(nth(2 row) selectedCells))))
  )
)

/* Clickable sort headers are implemented below with the report form. */
procedure(VBRMOSRegionReportRowBefore(a b)
  let((va vb sa sb)
    va = nth(VBRMOSRegionReportSortColumn a)
    vb = nth(VBRMOSRegionReportSortColumn b)
    if(and(VBRMOSRegionReportRealNumP(va) VBRMOSRegionReportRealNumP(vb))
      if(VBRMOSRegionReportSortAscending va < vb va > vb)
      progn(
        sa = sprintf(nil "%L" va)
        sb = sprintf(nil "%L" vb)
        if(VBRMOSRegionReportSortAscending
          strcmp(sa sb) < 0
          strcmp(sa sb) > 0)
      )
    )
  )
)

procedure(VBRMOSRegionReportInsertSorted(row rows)
  if(null(rows)
    list(row)
    if(VBRMOSRegionReportRowBefore(row car(rows))
      cons(row rows)
      cons(car(rows) VBRMOSRegionReportInsertSorted(row cdr(rows)))
    )
  )
)

procedure(VBRMOSRegionReportSortRows(rows)
  let((result)
    result = nil
    foreach(row rows
      result = VBRMOSRegionReportInsertSorted(row result)
    )
    result
  )
)

procedure(VBRMOSRegionReportRefreshSortHeaders()
  let((labels i label suffix)
    labels = list("Status" "Corner" "Hierarchy / device" "Model" "Type" "Region"
                  "Margin(V)" "Ids" "Vgs" "Vds" "Vth" "Vdsat" "Gm" "Gds" "Gm/Id")
    i = 0
    foreach(button VBRMOSRegionReportSortButtons
      label = nth(i labels)
      suffix = ""
      when(equal(i VBRMOSRegionReportSortColumn)
        suffix = if(VBRMOSRegionReportSortAscending then "  ^" else "  v"))
      hiSetButtonLabel(button strcat(label suffix))
      i = i + 1
    )
    t
  )
)

procedure(VBRMOSRegionReportSortBy(column)
  let((table)
    if(equal(column VBRMOSRegionReportSortColumn)
      VBRMOSRegionReportSortAscending = if(VBRMOSRegionReportSortAscending nil t)
      progn(
        VBRMOSRegionReportSortColumn = column
        VBRMOSRegionReportSortAscending = t
      )
    )
    VBRMOSRegionReportRows = VBRMOSRegionReportSortRows(VBRMOSRegionReportRows)
    table = or(when(VBRMOSRegionReportForm VBRMOSRegionReportForm~>VBRMOSRegionReportTable2)
               VBRMOSRegionReportTable)
    when(table
      VBRMOSRegionReportTable = table
      table~>choices = VBRMOSRegionReportRows
      VBRMOSRegionReportSelectedRow = nil
    )
    VBRMOSRegionReportRefreshSortHeaders()
    t
  )
)

/* Rebind the report field after native header sorting or a form resize.  Some
 * IC617 builds temporarily clear a report field's choices while redrawing it;
 * the rows themselves remain in VBRMOSRegionReportRows. */
procedure(VBRMOSRegionReportRefreshTable(force)
  let((table)
    table = or(when(VBRMOSRegionReportForm VBRMOSRegionReportForm~>VBRMOSRegionReportTable2)
               VBRMOSRegionReportTable)
    when(table
      VBRMOSRegionReportTable = table
      when(or(force
             and(length(VBRMOSRegionReportRows) > 0
                 or(null(table~>choices)
                    equal(length(table~>choices) 0))))
        table~>choices = VBRMOSRegionReportRows
      )
      VBRMOSRegionReportSelectedRow = nil
    )
    t
  )
)

procedure(VBRMOSRegionReportSummaryText(filtered allRows @optional (ruleDesc nil))
  let((shown total flagCount warnCount okCount desc)
    desc = if(and(stringp(ruleDesc) strlen(ruleDesc) > 0)
             ruleDesc
             VBRMOSRegionReportRuleDesc(
               or(VBRMOSRegionReportMarginRule "|Vds|-|Vdsat|(V)")
               or(VBRMOSRegionReportMarginOp "<")
               if(numberp(VBRMOSRegionReportMarginMV) then VBRMOSRegionReportMarginMV else 0.05)
               or(VBRMOSRegionReportMarginExpr "")
               VBRMOSRegionReportMarginErr))
    shown = length(filtered)
    total = length(allRows)
    flagCount = length(setof(r filtered equal(nth(0 r) "FLAG")))
    warnCount = length(setof(r filtered equal(nth(0 r) "WARN")))
    okCount = shown - flagCount - warnCount
    sprintf(nil "Showing %d / %d rows  |  FLAG (region != 2): %d  |  WARN (%s): %d  |  OK: %d"
            shown total flagCount desc warnCount okCount)
  )
)

procedure(VBRMOSRegionReportOnRuleChange()
  unless(VBRMOSRegionSuppressFilterCB
    let((form ruleF opF marginF exprF rule)
      form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
      ruleF = if(and(form form~>VBRMOSRegionReportRuleField2)
                 form~>VBRMOSRegionReportRuleField2
                 VBRMOSRegionReportRuleField)
      opF = if(and(form form~>VBRMOSRegionReportOpField2)
               form~>VBRMOSRegionReportOpField2
               VBRMOSRegionReportOpField)
      marginF = if(and(form form~>VBRMOSRegionReportMarginField2)
                   form~>VBRMOSRegionReportMarginField2
                   VBRMOSRegionReportMarginField)
      exprF = if(and(form form~>VBRMOSRegionReportExprField2)
                 form~>VBRMOSRegionReportExprField2
                 VBRMOSRegionReportExprField)
      rule = if(ruleF then ruleF~>value else "|Vds|-|Vdsat|(V)")
      VBRMOSRegionSuppressFilterCB = t
      errset(
        cond(
          (equal(rule "|Vds|-|Vdsat|(V)")
            when(opF opF~>value = "<")
            when(marginF marginF~>value = "5.000e-02")
          )
          (equal(rule "|Vds|-|Vov|(V)")
            when(opF opF~>value = "<")
            when(marginF marginF~>value = "5.000e-02")
          )
          (equal(rule "|Vgs|-|Vth|(V)")
            when(opF opF~>value = "<")
            when(marginF marginF~>value = "5.000e-02")
          )
          (equal(rule "|Vds|/|Vdsat|")
            when(opF opF~>value = "<")
            when(marginF marginF~>value = "1.200e+00")
          )
          (equal(rule "gm/Id(1/V)")
            when(opF opF~>value = ">")
            when(marginF marginF~>value = "2.000e+01")
          )
          (equal(rule "Custom")
            when(and(exprF equal(buildString(parseString(if(stringp(exprF~>value) exprF~>value "") " \t\r\n") "") ""))
              exprF~>value = "|vds| - 1.2*|vdsat|"
            )
          )
        )
        nil
      )
      VBRMOSRegionSuppressFilterCB = nil
      VBRMOSRegionReportApplyFilters()
    )
  )
)

procedure(VBRMOSRegionReportOnExprChange()
  unless(VBRMOSRegionSuppressFilterCB
    let((form ruleF exprF exprVal)
      form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
      ruleF = if(and(form form~>VBRMOSRegionReportRuleField2)
                 form~>VBRMOSRegionReportRuleField2
                 VBRMOSRegionReportRuleField)
      exprF = if(and(form form~>VBRMOSRegionReportExprField2)
                 form~>VBRMOSRegionReportExprField2
                 VBRMOSRegionReportExprField)
      exprVal = if(and(exprF stringp(exprF~>value)) exprF~>value "")
      when(and(ruleF strlen(buildString(parseString(exprVal " \t\r\n") "")) > 0)
        VBRMOSRegionSuppressFilterCB = t
        errset(ruleF~>value = "Custom" nil)
        VBRMOSRegionSuppressFilterCB = nil
      )
      VBRMOSRegionReportApplyFilters()
    )
  )
)

/* Programmatic CIW / script helper to customize saturation warning judgment.
 * Examples:
 *   VBRMOSRegionSetMarginRule("|Vds|-|Vdsat|(mV)" "<" 100)
 *   VBRMOSRegionSetMarginRule("|Vds|/|Vdsat|" "<" 1.5)
 *   VBRMOSRegionSetMarginRule("Custom" "<" 50 "(abs(vds) - 1.2*abs(vdsat))*1000")
 *   VBRMOSRegionSetMarginRule("Custom" nil nil "margin < 80 || ratio < 1.25") */
procedure(VBRMOSRegionSetMarginRule(rule @optional (op nil) (thresh nil) (expr nil))
  let((form newRule newOp newThresh newExpr)
    newRule = if(stringp(rule) then rule else or(VBRMOSRegionReportMarginRule "|Vds|-|Vdsat|(V)"))
    newOp = if(and(stringp(op) member(op list("<" "<=" ">" ">="))) then op else or(VBRMOSRegionReportMarginOp "<"))
    newThresh = if(numberp(thresh) then float(thresh)
                  else if(numberp(VBRMOSRegionReportMarginMV) then float(VBRMOSRegionReportMarginMV) else 0.05))
    newExpr = if(stringp(expr) then expr else or(VBRMOSRegionReportMarginExpr ""))
    VBRMOSRegionReportMarginRule = newRule
    VBRMOSRegionReportMarginOp = newOp
    VBRMOSRegionReportMarginMV = newThresh
    VBRMOSRegionReportMarginExpr = newExpr
    form = VBRMOSRegionReportForm
    when(form
      VBRMOSRegionSuppressFilterCB = t
      errset(
        progn(
          when(form~>VBRMOSRegionReportRuleField2
            form~>VBRMOSRegionReportRuleField2~>value = newRule)
          when(form~>VBRMOSRegionReportOpField2
            form~>VBRMOSRegionReportOpField2~>value = newOp)
          when(form~>VBRMOSRegionReportMarginField2
            form~>VBRMOSRegionReportMarginField2~>value = sprintf(nil "%.3e" float(newThresh)))
          when(form~>VBRMOSRegionReportExprField2
            form~>VBRMOSRegionReportExprField2~>value = newExpr)
        )
        nil
      )
      VBRMOSRegionSuppressFilterCB = nil
      VBRMOSRegionReportApplyFilters()
    )
    printf("[MOS region report] margin rule set: %s\n"
           VBRMOSRegionReportRuleDesc(newRule newOp newThresh newExpr VBRMOSRegionReportMarginErr))
    t
  )
)

procedure(VBRMOSRegionReportApplyFilters()
  unless(VBRMOSRegionSuppressFilterCB
    let((form table statusF hierarchyF excludeF ruleF opF marginF exprF modelF regionF cornerF summaryL
         status hierarchy exclude rule op expr model region corner thresholdMV ruleDesc filtered)
    form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
    cornerF = if(and(form form~>VBRMOSRegionReportCornerField2)
                 form~>VBRMOSRegionReportCornerField2
                 VBRMOSRegionReportCornerField)
    statusF = if(and(form form~>VBRMOSRegionReportStatusField2)
                 form~>VBRMOSRegionReportStatusField2
                 VBRMOSRegionReportStatusField)
    hierarchyF = if(and(form form~>VBRMOSRegionReportHierarchyField2)
                    form~>VBRMOSRegionReportHierarchyField2
                    VBRMOSRegionReportHierarchyField)
    excludeF = if(and(form form~>VBRMOSRegionReportExcludeField2)
                  form~>VBRMOSRegionReportExcludeField2
                  VBRMOSRegionReportExcludeField)
    ruleF = if(and(form form~>VBRMOSRegionReportRuleField2)
               form~>VBRMOSRegionReportRuleField2
               VBRMOSRegionReportRuleField)
    opF = if(and(form form~>VBRMOSRegionReportOpField2)
             form~>VBRMOSRegionReportOpField2
             VBRMOSRegionReportOpField)
    marginF = if(and(form form~>VBRMOSRegionReportMarginField2)
                 form~>VBRMOSRegionReportMarginField2
                 VBRMOSRegionReportMarginField)
    exprF = if(and(form form~>VBRMOSRegionReportExprField2)
               form~>VBRMOSRegionReportExprField2
               VBRMOSRegionReportExprField)
    modelF = if(and(form form~>VBRMOSRegionReportModelField2)
                form~>VBRMOSRegionReportModelField2
                VBRMOSRegionReportModelField)
    regionF = if(and(form form~>VBRMOSRegionReportRegionField2)
                 form~>VBRMOSRegionReportRegionField2
                 VBRMOSRegionReportRegionField)
    table = if(and(form form~>VBRMOSRegionReportTable2)
               form~>VBRMOSRegionReportTable2
               VBRMOSRegionReportTable)
    summaryL = if(and(form form~>VBRMOSRegionSummaryLabel2)
                  form~>VBRMOSRegionSummaryLabel2
                  VBRMOSRegionReportSummaryLabel)
    rule = if(ruleF then ruleF~>value else or(VBRMOSRegionReportMarginRule "|Vds|-|Vdsat|(V)"))
    op = if(opF then opF~>value else or(VBRMOSRegionReportMarginOp "<"))
    thresholdMV = VBRMOSRegionReportParseMarginMV(
                    if(marginF then marginF~>value else nil)
                    if(numberp(VBRMOSRegionReportMarginMV) then VBRMOSRegionReportMarginMV else 0.05))
    expr = if(and(exprF stringp(exprF~>value)) then exprF~>value else or(VBRMOSRegionReportMarginExpr ""))
    VBRMOSRegionReportMarginRule = rule
    VBRMOSRegionReportMarginOp = op
    VBRMOSRegionReportMarginMV = thresholdMV
    VBRMOSRegionReportMarginExpr = expr
    VBRMOSRegionReportAllRows = VBRMOSRegionReportRecomputeMargins(
                                  VBRMOSRegionReportAllRows rule op thresholdMV expr)
    ruleDesc = VBRMOSRegionReportRuleDesc(rule op thresholdMV expr VBRMOSRegionReportMarginErr)
    status = if(statusF then statusF~>value else "All")
    hierarchy = if(hierarchyF then hierarchyF~>value else "")
    exclude = if(excludeF then excludeF~>value else "")
    model = if(modelF then modelF~>value else "All")
    region = if(regionF then regionF~>value else "All")
    corner = if(cornerF then cornerF~>value else "All corners")
    when(equal(status "All") status = "")
    when(equal(model "All") model = "")
    when(equal(region "All") region = "")
    filtered = setof(row VBRMOSRegionReportAllRows
      VBRMOSRegionReportRowMatches(row status hierarchy model region corner exclude))
    VBRMOSRegionReportRows = filtered
    when(VBRMOSRegionReportSortColumn
      VBRMOSRegionReportRows = VBRMOSRegionReportSortRows(VBRMOSRegionReportRows))
    when(table
      VBRMOSRegionReportTable = table
      table~>choices = VBRMOSRegionReportRows
      VBRMOSRegionReportSelectedRow = nil
    )
    when(summaryL
      summaryL~>value = VBRMOSRegionReportSummaryText(VBRMOSRegionReportRows VBRMOSRegionReportAllRows ruleDesc)
    )
    printf("[MOS region report] filters applied: %d / %d rows (corner=%s status=%s warn=%s inc=%L exc=%L)\n"
           length(filtered) length(VBRMOSRegionReportAllRows)
           corner
           if(equal(status "") "All" status)
           ruleDesc
           hierarchy
           exclude)
    t
    )
  )
)

procedure(VBRMOSRegionReportResetFilters()
  let((form)
    form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
    when(form
      VBRMOSRegionSuppressFilterCB = t
      errset(
        progn(
          when(form~>VBRMOSRegionReportCornerField2
            form~>VBRMOSRegionReportCornerField2~>value = "All corners")
          when(form~>VBRMOSRegionReportStatusField2
            form~>VBRMOSRegionReportStatusField2~>value = "All")
          when(form~>VBRMOSRegionReportModelField2
            form~>VBRMOSRegionReportModelField2~>value = "All")
          when(form~>VBRMOSRegionReportRegionField2
            form~>VBRMOSRegionReportRegionField2~>value = "All")
          when(form~>VBRMOSRegionReportHierarchyField2
            form~>VBRMOSRegionReportHierarchyField2~>value = "")
          when(form~>VBRMOSRegionReportExcludeField2
            form~>VBRMOSRegionReportExcludeField2~>value = "")
          when(form~>VBRMOSRegionReportRuleField2
            form~>VBRMOSRegionReportRuleField2~>value = "|Vds|-|Vdsat|(V)")
          when(form~>VBRMOSRegionReportOpField2
            form~>VBRMOSRegionReportOpField2~>value = "<")
          when(form~>VBRMOSRegionReportMarginField2
            form~>VBRMOSRegionReportMarginField2~>value = "5.000e-02")
          when(form~>VBRMOSRegionReportExprField2
            form~>VBRMOSRegionReportExprField2~>value = "")
        )
        nil
      )
      VBRMOSRegionSuppressFilterCB = nil
    )
    VBRMOSRegionReportMarginRule = "|Vds|-|Vdsat|(V)"
    VBRMOSRegionReportMarginOp = "<"
    VBRMOSRegionReportMarginMV = 0.05
    VBRMOSRegionReportMarginExpr = ""
    VBRMOSRegionReportMarginErr = nil
    VBRMOSRegionReportApplyFilters()
  )
)

procedure(VBRMOSRegionReportQuickFlag()
  let((form)
    form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
    when(and(form form~>VBRMOSRegionReportStatusField2)
      form~>VBRMOSRegionReportStatusField2~>value = "FLAG"
    )
    VBRMOSRegionReportApplyFilters()
  )
)

procedure(VBRMOSRegionReportQuickIssues()
  let((form)
    form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
    when(and(form form~>VBRMOSRegionReportStatusField2)
      form~>VBRMOSRegionReportStatusField2~>value = "FLAG+WARN"
    )
    VBRMOSRegionReportApplyFilters()
  )
)

procedure(VBRMOSRegionReportMinimize()
  /* On IC617, hiFormUnmap() leaves a modeless (?dontBlock t) AppForm mapped
   * on screen.  hiFormCancel() actually hides the dialog while preserving the
   * formStruct, rows, and filter state; clicking the schematic MOS toolbar
   * button calls VBRMOSRegionReportShowHidden() to redisplay the form. */
  when(VBRMOSRegionReportForm
    errset(hiFormCancel(VBRMOSRegionReportForm) nil)
    VBRMOSRegionReportMinimized = t
  )
  when(VBRMOSRegionReportFilterForm
    errset(hiFormCancel(VBRMOSRegionReportFilterForm) nil)
    VBRMOSRegionReportFilterForm = nil
  )
  printf("[MOS region report] minimized (click the schematic MOS button to restore)\n")
  t
)

procedure(VBRMOSRegionReportShowHidden()
  when(VBRMOSRegionReportForm
    errset(hiDisplayForm(VBRMOSRegionReportForm) nil)
    VBRMOSRegionReportRefreshTable(t)
  )
  VBRMOSRegionReportMinimized = nil
  t
)

procedure(VBRMOSRegionReportPreferredSize(maximize)
  let((scr scrW scrH w h)
    scr = when(isCallable('hiGetMaxScreenCoords)
            car(errset(hiGetMaxScreenCoords() nil)))
    scrW = if(and(listp(scr) numberp(car(scr)) car(scr) > 400) car(scr) 1280)
    scrH = if(and(listp(scr) numberp(cadr(scr)) cadr(scr) > 300) cadr(scr) 800)
    if(maximize
      progn(
        w = max(640 scrW - 16)
        h = max(420 scrH - 36)
      )
      progn(
        w = min(1160 max(680 scrW - 40))
        h = min(700 max(440 scrH - 56))
      )
    )
    list(w h)
  )
)

procedure(VBRMOSRegionReportMaximize()
  VBRMOSRegionReportShowHidden()
  when(VBRMOSRegionReportForm
    hiSetFormSize(VBRMOSRegionReportForm VBRMOSRegionReportPreferredSize(t))
    VBRMOSRegionReportRefreshTable(t)
  )
  t
)

procedure(VBRMOSRegionReportRestore()
  VBRMOSRegionReportShowHidden()
  when(VBRMOSRegionReportForm
    hiSetFormSize(VBRMOSRegionReportForm VBRMOSRegionReportPreferredSize(nil))
  )
  /* Rebind after the resize; otherwise the native report field can redraw
   * without its current choices on this IC617 build. */
  VBRMOSRegionReportRefreshTable(t)
  t
)

/* ============================================================================
 * ADE XL / Maestro Integration: session detection, selected history lookup,
 * one-click loading, and Data View History right-click context menu.
 * ============================================================================ */

procedure(VBRMOSRegionSanitizeToken(text)
  let((out)
    out = if(stringp(text) then text else "default")
    rexCompile("[^A-Za-z0-9_.-]+")
    rexReplace(out "_" 0)
  )
)

procedure(VBRMOSRegionGetWindowADESession(win)
  let((res sess)
    when(and(win isCallable('axlGetWindowSession))
      res = errset(axlGetWindowSession(win) nil)
      when(and(res stringp(car(res)) strlen(car(res)) > 0)
        sess = car(res)
      )
    )
    sess
  )
)

procedure(VBRMOSRegionGetWindowADELSession(win)
  let((sevSess asiSess)
    /* Only genuine ADE L windows have a non-nil sevSession(win).  Never call
     * asiGetSession(win) blindly because IC617 returns a default session object
     * even for CIW and schematic windows. */
    when(and(win
             not(equal(win~>windowNum 1))
             null(win~>cellView)
             null(VBRMOSRegionGetWindowADESession(win))
             isCallable('sevSession)
             isCallable('sevEnvironment))
      sevSess = car(errset(sevSession(win) nil))
      when(sevSess
        asiSess = car(errset(sevEnvironment(sevSess) nil))
      )
    )
    asiSess
  )
)

procedure(VBRMOSRegionIsADESessionOpen(sess)
  let((open)
    open = nil
    when(and(stringp(sess) strlen(sess) > 0)
      foreach(w hiGetWindowList()
        when(equal(VBRMOSRegionGetWindowADESession(w) sess)
          open = t
        )
      )
    )
    open
  )
)

procedure(VBRMOSRegionFindMatchingADESession(lib cell)
  let((exactMatch sameLibMatch anyMatch s sdb tb sLib sCell)
    exactMatch = nil
    sameLibMatch = nil
    anyMatch = nil
    foreach(w hiGetWindowList()
      s = VBRMOSRegionGetWindowADESession(w)
      when(and(s VBRMOSRegionListHistories(s))
        unless(anyMatch anyMatch = s)
        sdb = car(errset(axlGetMainSetupDB(s) nil))
        tb = when(sdb VBRMOSRegionResolveADETestbench(sdb))
        sLib = car(errset(axlGetSessionLibName(s) nil))
        sCell = car(errset(axlGetSessionCellName(s) nil))
        when(and(stringp(lib) stringp(cell))
          when(or(and(listp(tb) equal(nth(0 tb) lib) equal(nth(1 tb) cell))
                  and(equal(sLib lib) equal(sCell cell)))
            unless(exactMatch exactMatch = s)
          )
          when(or(and(listp(tb) equal(nth(0 tb) lib))
                  equal(sLib lib))
            unless(sameLibMatch sameLibMatch = s)
          )
        )
      )
    )
    or(exactMatch sameLibMatch
       when(and(VBRMOSRegionIsADESessionOpen(VBRMOSRegionActiveSession)
                VBRMOSRegionListHistories(VBRMOSRegionActiveSession))
         VBRMOSRegionActiveSession)
       anyMatch)
  )
)

procedure(VBRMOSRegionFindMatchingADELSession(lib cell)
  let((exactMatch anyMatch asiSess sLib sCell)
    exactMatch = nil
    anyMatch = nil
    foreach(w hiGetWindowList()
      asiSess = VBRMOSRegionGetWindowADELSession(w)
      when(asiSess
        unless(anyMatch anyMatch = asiSess)
        sLib = when(isCallable('asiGetDesignLibName)
                 car(errset(asiGetDesignLibName(asiSess) nil)))
        sCell = when(isCallable('asiGetDesignCellName)
                  car(errset(asiGetDesignCellName(asiSess) nil)))
        when(and(stringp(lib) stringp(cell) equal(sLib lib) equal(sCell cell))
          unless(exactMatch exactMatch = asiSess)
        )
      )
    )
    or(exactMatch anyMatch)
  )
)

procedure(VBRMOSRegionFindActiveADESession()
  let((curWin sess found)
    curWin = errset(hiGetCurrentWindow() nil)
    when(and(curWin car(curWin))
      sess = VBRMOSRegionGetWindowADESession(car(curWin))
    )
    unless(sess
      /* Reuse remembered session only if it is still attached to an open window. */
      when(VBRMOSRegionIsADESessionOpen(VBRMOSRegionActiveSession)
        sess = VBRMOSRegionActiveSession
      )
    )
    unless(sess
      foreach(w hiGetWindowList()
        unless(found
          found = VBRMOSRegionGetWindowADESession(w)
        )
      )
      sess = found
    )
    sess
  )
)

procedure(VBRMOSRegionListHistories(sess)
  let((sdb histAll names resLoc files entry fullPath out)
    out = nil
    when(and(sess isCallable('axlGetMainSetupDB))
      sdb = car(errset(axlGetMainSetupDB(sess) nil))
      when(sdb
        when(isCallable('axlGetHistory)
          histAll = car(errset(axlGetHistory(sdb) nil))
          names = when(and(listp(histAll) listp(cadr(histAll))) cadr(histAll))
          /* Put newest registered histories first. */
          foreach(h reverse(names)
            when(and(stringp(h) strlen(h) > 0 not(member(h out)))
              out = cons(h out)
            )
          )
        )
        /* Also include on-disk history result folders under axlGetResultsLocation
         * (covers unsaved/restored histories whose PSF already exists on disk). */
        when(isCallable('axlGetResultsLocation)
          resLoc = car(errset(axlGetResultsLocation(sdb) nil))
          when(and(stringp(resLoc) isDir(resLoc))
            files = car(errset(getDirFiles(resLoc) nil))
            foreach(entry reverse(sort(copy(files) 'alphalessp))
              when(and(stringp(entry)
                       not(equal(entry "."))
                       not(equal(entry ".."))
                       not(equal(entry "psf"))
                       not(rexMatchp("^\\." entry))
                       not(member(entry out)))
                fullPath = strcat(resLoc "/" entry)
                when(isDir(fullPath)
                  out = cons(entry out)
                )
              )
            )
          )
        )
      )
    )
    reverse(out)
  )
)

procedure(VBRMOSRegionGetSelectedHistoryName(sess)
  let((curH hName histList)
    hName = nil
    when(and(sess isCallable('axlGetCurrentHistory) isCallable('axlGetHistoryName))
      curH = car(errset(axlGetCurrentHistory(sess) nil))
      when(and(numberp(curH) curH > 0)
        hName = car(errset(axlGetHistoryName(curH) nil))
      )
    )
    unless(and(stringp(hName) strlen(hName) > 0)
      histList = VBRMOSRegionListHistories(sess)
      when(histList
        hName = car(histList)
      )
    )
    hName
  )
)

procedure(VBRMOSRegionResolveADETestbench(sdb)
  let((tests firstTest testHandle args lib cell view)
    when(and(sdb isCallable('axlGetTests) isCallable('axlGetTest)
             isCallable('axlGetTestToolArgs))
      tests = car(errset(axlGetTests(sdb) nil))
      firstTest = when(and(listp(tests) listp(cadr(tests))) car(cadr(tests)))
      when(firstTest
        testHandle = car(errset(axlGetTest(sdb firstTest) nil))
        when(testHandle
          args = car(errset(axlGetTestToolArgs(testHandle) nil))
          lib = cadr(assoc("lib" args))
          cell = cadr(assoc("cell" args))
          view = or(cadr(assoc("view" args)) "schematic")
        )
      )
    )
    when(and(stringp(lib) stringp(cell))
      list(lib cell view)
    )
  )
)

procedure(VBRMOSRegionResolveHistoryPaths(sess histName)
  let((sdb resLoc lib cell view cvObj cvDir histDir rdbPath hEntry
       cand1 cand2 cand3 tbInfo designLabel)
    sdb = car(errset(axlGetMainSetupDB(sess) nil))
    resLoc = when(sdb car(errset(axlGetResultsLocation(sdb) nil)))
    lib = car(errset(axlGetSessionLibName(sess) nil))
    cell = car(errset(axlGetSessionCellName(sess) nil))
    view = car(errset(axlGetSessionViewName(sess) nil))
    cvObj = when(and(lib cell view) ddGetObj(lib cell view))
    cvDir = when(cvObj cvObj~>readPath)
    histDir = when(and(stringp(resLoc) stringp(histName))
                strcat(resLoc "/" histName))
    /* Locate matching .rdb for accurate corner names. */
    when(and(sdb stringp(histName) isCallable('axlGetHistoryEntry)
             isCallable('axlGetHistoryResults))
      hEntry = car(errset(axlGetHistoryEntry(sdb histName) nil))
      when(and(numberp(hEntry) hEntry > 0)
        rdbPath = car(errset(axlGetHistoryResults(hEntry) nil))
      )
    )
    unless(and(stringp(rdbPath) isFile(rdbPath))
      rdbPath = nil
      cand1 = when(and(stringp(cvDir) stringp(histName))
                strcat(cvDir "/results/maestro/" histName ".rdb"))
      cand2 = when(and(stringp(cvDir) stringp(histName))
                strcat(cvDir "/results/data/" histName ".rdb"))
      cand3 = when(and(stringp(resLoc) stringp(histName))
                strcat(resLoc "/" histName ".rdb"))
      cond(
        (and(cand1 isFile(cand1)) rdbPath = cand1)
        (and(cand2 isFile(cand2)) rdbPath = cand2)
        (and(cand3 isFile(cand3)) rdbPath = cand3)
      )
    )
    unless(and(stringp(histDir) isDir(histDir))
      when(and(stringp(rdbPath) stringp(histName))
        let((rdbDir altDir)
          rdbDir = VBRMOSRegionParentDir(rdbPath)
          altDir = when(rdbDir strcat(rdbDir "/" histName))
          when(and(altDir isDir(altDir))
            histDir = altDir
          )
        )
      )
    )
    tbInfo = VBRMOSRegionResolveADETestbench(sdb)
    designLabel = if(and(lib cell view)
                    sprintf(nil "%s/%s/%s" lib cell view)
                    "ADE")
    list(histDir rdbPath tbInfo designLabel)
  )
)

/* One-click entry point from ADE L / Test Editor toolbar. */
procedure(VBRMOSRegionReportFromADEL(asiSess @optional (outDir nil))
  prog((psfDir dcopInfo lib cell view designLabel script cmd rc)
    unless(asiSess
      warn("VBR MOS report: no open ADE L session found\n")
      return(nil)
    )
    when(isCallable('asiGetResultsPsfDir)
      psfDir = car(errset(asiGetResultsPsfDir(asiSess) nil))
    )
    unless(and(stringp(psfDir) isDir(psfDir))
      when(isCallable('asiGetPsfDir)
        psfDir = car(errset(asiGetPsfDir(asiSess) nil))
      )
    )
    dcopInfo = when(and(stringp(psfDir) isDir(psfDir))
                 strcat(psfDir "/dcOpInfo.info"))
    unless(and(stringp(dcopInfo) isFile(dcopInfo))
      warn("VBR MOS report: ADE L dcOpInfo.info not found under %L\n" psfDir)
      return(nil)
    )
    lib = when(isCallable('asiGetDesignLibName)
            car(errset(asiGetDesignLibName(asiSess) nil)))
    cell = when(isCallable('asiGetDesignCellName)
             car(errset(asiGetDesignCellName(asiSess) nil)))
    view = or(when(isCallable('asiGetDesignViewName)
                car(errset(asiGetDesignViewName(asiSess) nil)))
              "schematic")
    designLabel = if(and(stringp(lib) stringp(cell))
                    sprintf(nil "%s/%s/%s" lib cell view)
                    "ADE-L")
    unless(and(stringp(outDir) strlen(outDir) > 0)
      outDir = sprintf(nil "/tmp/vbr_mos_adel_%s"
                       VBRMOSRegionSanitizeToken(designLabel))
    )
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    unless(VBRMOSRegionCheckScriptReadable(script "report_mos_regions.py")
      return(nil)
    )
    cmd = sprintf(nil "%s \"%s\" \"%s\" --design \"%s\" -o \"%s\""
                  VBRMOSRegionGetPythonCmd() script dcopInfo designLabel outDir)
    printf("[MOS region report] loading ADE L DC result (%s)\n" designLabel)
    rc = VBRMOSRegionRunParserCmd(cmd outDir dcopInfo)
    when(rc != 0
      return(nil)
    )
    when(and(stringp(lib) stringp(cell))
      VBRMOSRegionActiveTestbench = list(lib cell view)
    )
    VBRMOSRegionActiveSourceLabel = sprintf(nil "%s  [ADE-L]" designLabel)
    VBRMOSRegionPopupOutDir = outDir
    return(VBRMOSRegionReportShowTable(outDir))
  )
)

/* One-click entry point from ADE XL / Maestro toolbar, Data View right-click
 * menu, or the report window's History selector. */
procedure(VBRMOSRegionReportFromADE(@optional (sess nil) (histName nil) (outDir nil))
  prog((resolvedSess resolvedHist histList info histDir rdbPath tbInfo
        designLabel script cmd rc)
    resolvedSess = if(and(stringp(sess) strlen(sess) > 0)
                     sess
                     VBRMOSRegionFindActiveADESession())
    unless(resolvedSess
      warn("VBR MOS report: no open ADE XL or Maestro session found\n")
      return(nil)
    )
    histList = VBRMOSRegionListHistories(resolvedSess)
    resolvedHist = if(and(stringp(histName) strlen(histName) > 0)
                     histName
                     VBRMOSRegionGetSelectedHistoryName(resolvedSess))
    unless(and(stringp(resolvedHist) strlen(resolvedHist) > 0)
      warn("VBR MOS report: no simulation history found in session %s\n" resolvedSess)
      return(nil)
    )
    info = VBRMOSRegionResolveHistoryPaths(resolvedSess resolvedHist)
    histDir = nth(0 info)
    rdbPath = nth(1 info)
    tbInfo = nth(2 info)
    designLabel = nth(3 info)
    unless(and(stringp(histDir) isDir(histDir))
      warn("VBR MOS report: history results directory not found: %L\n" histDir)
      return(nil)
    )
    unless(and(stringp(outDir) strlen(outDir) > 0)
      outDir = sprintf(nil "/tmp/vbr_mos_ade_%s_%s"
                       VBRMOSRegionSanitizeToken(designLabel)
                       VBRMOSRegionSanitizeToken(resolvedHist))
    )
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    unless(VBRMOSRegionCheckScriptReadable(script "report_mos_regions.py")
      return(nil)
    )
    cmd = sprintf(nil "%s \"%s\" --history-dir \"%s\" --history-name \"%s\" --design \"%s\" -o \"%s\""
                  VBRMOSRegionGetPythonCmd() script histDir resolvedHist designLabel outDir)
    when(and(stringp(rdbPath) isFile(rdbPath))
      cmd = sprintf(nil "%s --rdb \"%s\"" cmd rdbPath)
    )
    printf("[MOS region report] loading ADE/Maestro history %s (%s)\n" resolvedHist designLabel)
    rc = VBRMOSRegionRunParserCmd(cmd outDir histDir)
    when(rc != 0
      return(nil)
    )
    VBRMOSRegionActiveSession = resolvedSess
    VBRMOSRegionActiveHistory = resolvedHist
    VBRMOSRegionActiveHistories = if(member(resolvedHist histList)
                                    histList
                                    cons(resolvedHist histList))
    VBRMOSRegionActiveTestbench = tbInfo
    VBRMOSRegionActiveSourceLabel = sprintf(nil "%s  [%s]" designLabel resolvedHist)
    VBRMOSRegionPopupOutDir = outDir
    return(VBRMOSRegionReportShowTable(outDir))
  )
)

procedure(VBRMOSRegionReportLoadSelectedADE()
  VBRMOSRegionReportFromADE(nil nil nil)
)

procedure(VBRMOSRegionReportOnHistoryChange()
  let((form hField chosen)
    form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
    hField = if(and(form form~>VBRMOSRegionReportHistoryField2)
                form~>VBRMOSRegionReportHistoryField2
                VBRMOSRegionReportHistoryField)
    chosen = when(hField hField~>value)
    when(and(stringp(chosen)
             not(equal(chosen "(none)"))
             not(equal(chosen VBRMOSRegionActiveHistory)))
      VBRMOSRegionReportFromADE(VBRMOSRegionActiveSession chosen nil)
    )
    t
  )
)

/* Right-click context menu hook in ADE XL & Maestro Data View -> History tab. */
procedure(axlGetDataViewHistoryUserMenu(axlSession historySDB)
  let((hName cb)
    hName = car(errset(axlGetHistoryName(historySDB) nil))
    unless(stringp(hName) hName = "")
    cb = sprintf(nil "VBRMOSRegionReportFromADE(%L %L)" axlSession hName)
    list(
      list("MOS DC Region Report" cb "false")
      list("MOS DC Region Report Help" "VBRMOSRegionReportShowHelp(\"guide\")" "false")
    )
  )
)

procedure(VBRMOSRegionReportFindInstance(cv instName)
  let((exact low)
    exact = car(setof(i cv~>instances i~>name == instName))
    if(exact
      exact
      progn(
        low = lowerCase(instName)
        car(setof(i cv~>instances equal(lowerCase(i~>name) low)))
      )
    )
  )
)

procedure(VBRMOSRegionReportFindSchematicWindow(libName cellName)
  let((found)
    found = nil
    foreach(candidate hiGetWindowList()
      when(and(candidate~>cellView
               equal(candidate~>cellView~>libName libName)
               equal(candidate~>cellView~>cellName cellName)
               equal(candidate~>cellView~>viewName "schematic"))
        found = candidate
      )
    )
    found
  )
)

/* IC617 report fields do not return one stable type for ~>value: depending on
 * whether the field was clicked, sorted, or redrawn, it can be an integer
 * index, a one-element list containing that index, or the row itself.  Keep
 * this conversion in one place so the Open button remains usable after a
 * schematic window has been closed and the report field has been redrawn. */
procedure(VBRMOSRegionReportCoerceSelectedRow(value rows)
  if(numberp(value)
    nth(value rows)
    if(and(listp(value) numberp(car(value)))
      nth(car(value) rows)
      if(and(listp(value) listp(car(value)))
        car(value)
        if(listp(value) value nil)
      )
    )
  )
)

/* Open the deepest schematic that contains the selected instance.  Selection
 * is used instead of a custom highlight set because it is supported by the
 * installed IC617 build and remains visible after the window is focused. */
procedure(VBRMOSRegionReportOpenPath(path)
  let((parts currentLib currentCell cv inst leaf win nextCv nextLib nextCell
       targetCv targetInst i matchedWin tbLib tbCell)
    parts = parseString(path ".")
    currentLib = nil
    currentCell = nil
    cv = nil
    /* 1. Prefer the active ADE XL / Maestro testbench when loaded from ADE. */
    when(and(listp(VBRMOSRegionActiveTestbench)
             length(VBRMOSRegionActiveTestbench) >= 2)
      tbLib = nth(0 VBRMOSRegionActiveTestbench)
      tbCell = nth(1 VBRMOSRegionActiveTestbench)
      cv = dbOpenCellViewByType(tbLib tbCell "schematic" nil "r")
      when(cv
        if(or(VBRMOSRegionReportFindInstance(cv car(parts))
              and(length(parts) >= 2
                  VBRMOSRegionReportFindInstance(cv cadr(parts))))
          progn(
            currentLib = tbLib
            currentCell = tbCell
          )
          progn(
            dbClose(cv)
            cv = nil
          )
        )
      )
    )
    /* 2. Otherwise prefer an already open schematic window matching PATH. */
    unless(cv
      foreach(candidate hiGetWindowList()
        when(and(null(matchedWin)
                 candidate~>cellView
                 equal(candidate~>cellView~>viewName "schematic"))
          when(or(VBRMOSRegionReportFindInstance(candidate~>cellView car(parts))
                  and(length(parts) >= 2
                      VBRMOSRegionReportFindInstance(candidate~>cellView cadr(parts))))
            matchedWin = candidate
            currentLib = candidate~>cellView~>libName
            currentCell = candidate~>cellView~>cellName
          )
        )
      )
      when(and(currentLib currentCell)
        cv = dbOpenCellViewByType(currentLib currentCell "schematic" nil "r")
      )
    )
    /* If no active ADE testbench or open schematic matched PATH, warn clearly. */
    unless(cv
      warn("VBR MOS report: no open schematic or active ADE testbench contains %s\n" path)
    )
    when(cv
      /* If the matched open schematic is already the DUT cell (contains the
       * leaf directly rather than the top wrapper instance), strip the wrapper
       * prefix before descending. */
      when(and(length(parts) >= 2
               null(VBRMOSRegionReportFindInstance(cv car(parts)))
               VBRMOSRegionReportFindInstance(cv cadr(parts)))
        parts = cdr(parts)
      )
      /* The report path may begin at a TB wrapper instance (DUT, I_BGR, etc.).
       * Enter its master when present before resolving remaining instances. */
      when(and(length(parts) >= 2
               VBRMOSRegionReportFindInstance(cv car(parts)))
        inst = VBRMOSRegionReportFindInstance(cv car(parts))
        when(inst
          /* Cache these before dbClose(cv); instance properties can become
           * invalid as soon as their owning cellview is closed. */
          nextLib = inst~>libName
          nextCell = inst~>cellName
          nextCv = dbOpenCellViewByType(nextLib nextCell "schematic" nil "r")
          when(nextCv
            dbClose(cv)
            cv = nextCv
            currentLib = nextLib
            currentCell = nextCell
          )
        )
        parts = cdr(parts)
      )
      for(i 0 length(parts)-1
        leaf = nth(i parts)
        inst = VBRMOSRegionReportFindInstance(cv leaf)
        /* If an intermediate subblock was flattened after simulation, fall back
         * to checking whether the final leaf exists directly in cv. */
        when(and(null(inst) i < length(parts)-1)
          let((finalLeaf directInst)
            finalLeaf = car(last(parts))
            directInst = VBRMOSRegionReportFindInstance(cv finalLeaf)
            when(directInst
              leaf = finalLeaf
              inst = directInst
              i = length(parts) - 1
            )
          )
        )
        unless(inst
          error("VBR MOS report: instance %s not found in %s/%s\n" leaf currentLib currentCell)
        )
        when(i < length(parts)-1
          nextLib = inst~>libName
          nextCell = inst~>cellName
          nextCv = dbOpenCellViewByType(nextLib nextCell "schematic" nil "r")
          unless(nextCv
            error("VBR MOS report: cannot open %s/%s/schematic\n" nextLib nextCell)
          )
          dbClose(cv)
          cv = nextCv
          currentLib = nextLib
          currentCell = nextCell
        )
      )
      /* Reuse an already open schematic window.  This prevents repeated
       * button presses from creating a stack of windows and makes the active
       * cellview deterministic after the user closes/reopens a schematic. */
      win = VBRMOSRegionReportFindSchematicWindow(currentLib currentCell)
      unless(win
        win = deOpenCellView(currentLib currentCell "schematic" "schematic" nil "r")
      )
      when(win
        /* Always resolve the leaf again in the cellview actually attached to
         * the newly opened schematic window.  Reusing an instance object from
         * a read-only cellview works once, but fails after the user closes and
         * reopens the schematic or when a second window is created. */
        targetCv = win~>cellView
        targetInst = if(targetCv then VBRMOSRegionReportFindInstance(targetCv leaf) else nil)
        hiRaiseWindow(win)
        geDeselectAll(win)
        when(targetInst
          geSelectObject(targetInst)
        )
        hiRedraw(win)
        if(targetInst
          printf("[MOS region report] opened %s/%s and selected %s\n" currentLib currentCell leaf)
          warn("VBR MOS report: opened %s/%s but instance %s was not found in the active window\n"
               currentLib currentCell leaf)
        )
        targetInst
      )
    )
  )
)

procedure(VBRMOSRegionReportOpenSelected()
  let((value row path selected index activeForm activeTable rows)
    /* IC617 stores the selected zero-based row directly in the report
     * field's value property.  hiReportGetSelectedItems is not compatible
     * with this report-field implementation and emits a CIW warning. */
    /* Prefer the saved callback selection.  It survives closing the
     * schematic and is not affected by a report-field redraw. */
    /* A form that survived a SKILL reload may still invoke this callback
     * while the global table handle is nil.  Recover the table directly from
     * the form that owns the pressed button. */
    activeForm = hiGetCurrentForm()
    activeTable = if(activeForm then activeForm~>VBRMOSRegionReportTable2 else nil)
    rows = if(VBRMOSRegionReportRows then VBRMOSRegionReportRows
            else if(activeTable then activeTable~>choices else nil))
    when(activeTable
      VBRMOSRegionReportTable = activeTable
    )
    row = if(listp(VBRMOSRegionReportSelectedRow)
          then VBRMOSRegionReportSelectedRow
          else nil)
    unless(row
      selected = if(activeTable then activeTable~>value
                   else if(VBRMOSRegionReportTable then VBRMOSRegionReportTable~>value else nil))
      when(selected
        /* IC617 returns either a zero-based index, a list containing the
         * index, or the selected row itself depending on report-field state. */
        row = VBRMOSRegionReportCoerceSelectedRow(selected rows)
      )
    )
    when(row
      path = if(listp(row) then nth(2 row) else nil)
      when(path
        VBRMOSRegionReportOpenPath(path)
      )
    )
    unless(path
      warn("VBR MOS report: select a table row first\n")
    )
    t
  )
)

procedure(VBRMOSRegionReportTableChanged(field scope)
  /* This IC617 build invokes the callback with field and scope.  The selected
   * zero-based row is available in the field value; do not call
   * hiReportGetSelectedItems here because it is unsupported in this build. */
  let((selectedItems)
    when(field
      VBRMOSRegionReportTable = field
    )
    /* Sorting a native report header can momentarily expose an empty value or
     * choices property.  Do not treat that transient state as data loss. */
    VBRMOSRegionReportRefreshTable(nil)
    selectedItems = if(VBRMOSRegionReportTable then VBRMOSRegionReportTable~>value else nil)
    when(selectedItems
      VBRMOSRegionReportSelectedRow =
        VBRMOSRegionReportCoerceSelectedRow(selectedItems VBRMOSRegionReportRows)
    )
  )
  t
)

/* ============================================================================
 * Built-in Help Menu Bar & Resizable Help Guide Viewer
 * ============================================================================ */

/* Locate external UTF-8 Chinese Help file (HELP_CN.md) so the SKILL source
 * stays 100% pure ASCII (required by IC 6.1.7 load()) while the GUI Help
 * viewer can display full Chinese instructions seamlessly. */
procedure(VBRMOSRegionGetHelpCNPath()
  let((dirs scriptPath scriptDir repoDir candidates)
    dirs = VBRMOSRegionCandidateDirs()
    scriptPath = car(errset(VBRMOSRegionGetScriptPath("report_mos_regions.py") nil))
    scriptDir = when(stringp(scriptPath) VBRMOSRegionParentDir(scriptPath))
    repoDir = when(stringp(scriptDir) VBRMOSRegionParentDir(scriptDir))
    candidates = nil
    foreach(d dirs
      candidates = append1(candidates strcat(d "/HELP_CN.md"))
    )
    when(and(stringp(repoDir) strlen(repoDir) > 0)
      candidates = append1(candidates strcat(repoDir "/HELP_CN.md"))
    )
    VBRMOSRegionFindReadableFile(candidates)
  )
)

procedure(VBRMOSRegionReportReadHelpCN(topic)
  let((helpFile port line marker capturing body)
    helpFile = VBRMOSRegionGetHelpCNPath()
    body = nil
    when(and(stringp(helpFile) VBRMOSRegionFileReadableP(helpFile))
      marker = strcat("<!-- TOPIC:" topic " -->")
      port = infile(helpFile)
      when(port
        capturing = nil
        body = ""
        while(gets(line port)
          cond(
            (nindex(line marker)
              capturing = t
            )
            (and(capturing nindex(line "<!-- TOPIC:"))
              capturing = nil
            )
            (capturing
              body = strcat(body line)
            )
          )
        )
        close(port)
      )
    )
    when(and(stringp(body) equal(strlen(body) 0))
      body = nil
    )
    body
  )
)

procedure(VBRMOSRegionReportHelpContent(topic @optional (lang nil))
  let((useLang cnBody)
    useLang = if(stringp(lang) then lang else or(VBRMOSRegionHelpLang "zh"))
    when(equal(useLang "zh")
      cnBody = VBRMOSRegionReportReadHelpCN(topic)
    )
    if(stringp(cnBody)
      cnBody
      VBRMOSRegionReportHelpContentEN(topic)
    )
  )
)

procedure(VBRMOSRegionReportHelpContentEN(topic)
  cond(
    (equal(topic "warn")
      buildString(list(
        "=== 2. Saturation Margin Warning Rules (Unified Absolute-Value Screening) ==="
        ""
        "Status Levels (all electrical columns use unified SI scientific notation):"
        "  FLAG : Spectre region != 2  (0=cutoff, 1=triode, 3=subthreshold, 4=breakdown)"
        "  WARN : region == 2 AND the active saturation margin rule triggers"
        "  OK   : region == 2 AND margin passes the active rule"
        ""
        "Why Absolute Values Are Used:"
        "  Spectre dcOpInfo reports positive Vds, Vdsat, Vgs, Vth for NMOS and"
        "  negative values for PMOS.  All built-in WARN rules take absolute values"
        "  (|Vds|, |Vdsat|, |Vgs|, |Vth|) so NMOS and PMOS are screened uniformly"
        "  under one rule without splitting PMOS vs NMOS branches."
        "  (The table still displays exact signed Spectre voltages for inspection.)"
        ""
        "Built-in WARN Rules (select in 'WARN Rule' dropdown):"
        "  1. |Vds|-|Vdsat|(V)   (default: < 5.000e-02 V = 50 mV)"
        "     Saturation headroom magnitude: abs(vds) - abs(vdsat)"
        "  2. |Vds|-|Vov|(V)     (default: < 5.000e-02 V)"
        "     Overdrive headroom: abs(vds) - (abs(vgs) - abs(vth))"
        "  3. |Vgs|-|Vth|(V)     (default: < 5.000e-02 V)"
        "     Overdrive voltage magnitude (weak-inversion / subthreshold warning)"
        "  4. |Vds|/|Vdsat|      (default: < 1.200e+00)"
        "     Saturation ratio; ideal for low-VDD / cascode stacks"
        "  5. gm/Id(1/V)         (default: > 2.000e+01)"
        "     Transconductance efficiency check"
        "  6. Custom             (user-defined expression in 'Custom Expr')"
        ""
        "Thresh input accepts standard decimals or scientific notation:"
        "  Examples: 0.05 , 50e-3 , 5.000e-02 , 0.15 , 1.5"
        "Changing WARN Rule / Op / Thresh / Custom Expr recalculates every row"
        "instantly in Virtuoso without re-running Python or Spectre."
      ) "\n")
    )
    (equal(topic "expr")
      buildString(list(
        "=== 3. Custom Expression Syntax & Examples (Custom Expr) ==="
        ""
        "Typing any expression in 'Custom Expr' automatically switches WARN Rule"
        "to 'Custom' and evaluates safely with an AST whitelist (no unsafe calls)."
        "All voltages are in SI Volts (matching Spectre dcOpInfo & table columns)."
        ""
        "Available Variables (case-insensitive):"
        "  Raw signed Spectre voltages & currents (NMOS +, PMOS -):"
        "    vds, vdsat, vgs, vth, ids (alias: id)"
        "  Absolute-value / precomputed quantities (NMOS & PMOS unified):"
        "    vds_eff = |vds|      vdsat_eff = |vdsat|"
        "    vgs_eff = |vgs|      vth_eff   = |vth|"
        "    vov     = |vgs| - |vth|"
        "    margin  = |vds| - |vdsat|"
        "    ratio   = |vds| / |vdsat|"
        "  Small-signal & other:"
        "    gm, gds, gmoverid, region, thresh"
        ""
        "Supported Operators & Functions:"
        "  Math    : +  -  *  /  **  |x|  abs(x)  min(a,b)  max(a,b)  sqrt(x)"
        "  Compare : <  <=  >  >=  ==  !="
        "  Logic   : && (or 'and')   || (or 'or')   ! (or 'not')"
        ""
        "Dual-Mode Evaluation (use |x| or abs(x) so PMOS & NMOS share one rule):"
        "  A) Numeric expression -> updates Margin(V) column and compares with Op + Thresh"
        "     Examples:"
        "       |vds| - 1.2*|vdsat|                (set Op=< , Thresh=50e-3)"
        "       |vdsat|                            (set Op=< , Thresh=0.15)"
        "       |vds| / |vdsat|                    (set Op=< , Thresh=1.5)"
        "       gm / gds                           (intrinsic gain check, Op=< , Thresh=20)"
        "  B) Boolean expression -> directly flags WARN when true (for region == 2)"
        "     Examples:"
        "       |vds| - |vdsat| < 100e-3 || |vds|/|vdsat| < 1.25"
        "       |vds| < 1.2*|vdsat| + 50e-3"
        "       margin < 100e-3 && gmoverid > 12"
        "       |vgs| - |vth| < 50e-3"
      ) "\n")
    )
    (equal(topic "filter")
      buildString(list(
        "=== 4. Whitelist / Blacklist Filters & CIW / CLI Reference ==="
        ""
        "Include (Whitelist) & Exclude (Blacklist):"
        "  * Enter comma, semicolon, or space-separated case-insensitive substrings."
        "  * Include : keep ONLY devices whose hierarchy/path matches ANY token."
        "              Example: I_EA, I_BGR"
        "  * Exclude : hide devices whose hierarchy/path matches ANY token."
        "              Example: I_DIG, MN_SU, MN_PULL, SW_"
        "  * Quick Buttons:"
        "      FLAG + WARN : show all hard region failures + low-margin warnings"
        "      Only FLAG   : show only region != 2 devices"
        "      Reset       : clear all filters and restore |Vds|-|Vdsat| < 5.000e-02"
        ""
        "Table & Schematic Navigation:"
        "  * Click any column header to sort ascending/descending."
        "  * Select a row and click 'Open / Highlight selected' to descend from the"
        "    active testbench into the deepest schematic and highlight the MOS device."
        "  * Minimize hides the window while preserving all data & filter state."
        ""
        "CIW SKILL API (works in both CIW-only and UI-button editions):"
        "  VBRMOSRegionReportOpen()                   ; Auto-load active ADE/Maestro/ADE L"
        "  VBRMOSRegionReportFromADE()                ; Load selected ADE XL / Maestro history"
        "  VBRMOSRegionReportFromADE(sess histName)   ; Load specific session & history"
        "  VBRMOSRegionReport(dcopInfo outDir)        ; Parse single dcOpInfo.info"
        "  VBRMOSRegionReportShowTable(outDir)        ; Open table from mos_regions.csv"
        "  VBRMOSRegionSetMarginRule(rule op val [expr])"
        "    e.g. VBRMOSRegionSetMarginRule(\"|Vds|-|Vdsat|(V)\" \"<\" 0.1)"
        "    e.g. VBRMOSRegionSetMarginRule(\"Custom\" \"<\" 0.05 \"|vds| - 1.2*|vdsat|\")"
        "  VBRMOSRegionReportOpenPath(\"I_DUT.I_EA.M6\"); Open & highlight schematic MOS"
        "  VBRMOSRegionReportShowHidden()             ; Restore minimized window"
        "  VBRMOSRegionReportShowHelp(\"guide\")        ; Open this Help window"
        ""
        "Standalone Python CLI:"
        "  python3 scripts/report_mos_regions.py --history-dir <dir> -o <out> \\"
        "    --exclude \"I_DIG,MN_SU,MN_PULL\" \\"
        "    --margin-expr \"|vds| - 1.2*|vdsat|\" --margin-val 0.05"
      ) "\n")
    )
    (t
      buildString(list(
        "=== 1. Quick Start & Overview (Virtuoso MOS DC Region Report v1.1) ==="
        ""
        "Purpose:"
        "  Read-only DC operating-point checker for Cadence Virtuoso + Spectre."
        "  Parses single runs or multi-corner ADE XL / Maestro histories (both"
        "  binary BINPSF and ASCII dcOpInfo.info, with .rdb corner name mapping)."
        ""
        "Spectre Prerequisite:"
        "  Enable 'Save DC Operating Point' in ADE (dcOpInfo info what=oppoint where=rawfile)."
        ""
        "UI Entry Points (UI Button Edition):"
        "  1. Maestro / ADE XL toolbar 'MOS' button -> loads selected/latest history"
        "  2. Data View -> History right-click      -> 'MOS DC Region Report'"
        "  3. Schematic toolbar 'MOS' button        -> matches active ADE session"
        "  4. ADE L / Test Editor 'MOS' button      -> loads latest psf/dcOpInfo.info"
        "  5. Report window top bar                 -> switch ADE History & reload"
        ""
        "CIW-Only Edition (zero UI hooks/timers):"
        "  load(\".../versions/ciw/virtuoso_mos_region_report_ciw.il\")"
        "  VBRMOSRegionReportOpen()"
        ""
        "Spectre MOS Region Codes:"
        "  0 = Cutoff        -> FLAG      3 = Subthreshold -> FLAG"
        "  1 = Triode/Linear -> FLAG      4 = Breakdown    -> FLAG"
        "  2 = Saturation    -> OK (or WARN if saturation margin rule triggers)"
        ""
        "Generated Output Files (default /tmp/vbr_mos_ade_<design>_<history>/):"
        "  mos_regions.csv         - Full flat data table"
        "  mos_regions.json        - Structured metadata + device records"
        "  mos_regions.html        - Standalone interactive browser report"
        "  mos_regions_summary.txt - Plain-text sign-off summary"
        ""
        "Use the top buttons above (Quick Guide | WARN Rules | Custom Expr | Filters & API)"
        "to switch Help topics."
      ) "\n")
    )
  )
)

procedure(VBRMOSRegionReportCloseHelp()
  let((oldProc)
    oldProc = VBRMOSRegionHelpProc
    VBRMOSRegionHelpProc = nil
    when(and(oldProc isCallable('ipcKillProcess))
      errset(ipcKillProcess(oldProc) nil)
    )
    when(VBRMOSRegionHelpForm
      errset(hiFormDone(VBRMOSRegionHelpForm) nil)
      VBRMOSRegionHelpForm = nil
    )
    VBRMOSRegionHelpTextField = nil
    t
  )
)

/* Async exit callback for help_viewer_cn.py: if the external UTF-8 GUI viewer
 * cannot start on a host (e.g. missing GTK3/Qt/Tk/zenity), automatically open
 * Virtuoso's guaranteed built-in native Help dialog instead of silently showing
 * nothing. */
procedure(VBRMOSRegionOnHelpViewerExit(cid status)
  when(equal(cid VBRMOSRegionHelpProc)
    VBRMOSRegionHelpProc = nil
    when(not(equal(status 0))
      printf("[MOS region report] external UTF-8 Help viewer unavailable (status %L); opening built-in Virtuoso Help window.\n" status)
      VBRMOSRegionReportShowNativeHelp(or(VBRMOSRegionHelpTopic "guide"))
    )
  )
  t
)

procedure(VBRMOSRegionReportLaunchGTKHelp(topic lang)
  let((viewer helpFile cmd proc oldProc extraArgs)
    viewer = car(errset(VBRMOSRegionGetScriptPath("help_viewer_cn.py") nil))
    helpFile = VBRMOSRegionGetHelpCNPath()
    extraArgs = getShellEnvVar("VBR_MOS_REGION_HELP_ARGS")
    if(and(stringp(viewer) VBRMOSRegionFileReadableP(viewer)
           stringp(helpFile) VBRMOSRegionFileReadableP(helpFile)
           isCallable('ipcBeginProcess))
      progn(
        oldProc = VBRMOSRegionHelpProc
        VBRMOSRegionHelpProc = nil
        when(and(oldProc isCallable('ipcKillProcess))
          errset(ipcKillProcess(oldProc) nil)
        )
        cmd = sprintf(nil "%s \"%s\" --help-file \"%s\" --topic \"%s\" --lang \"%s\""
                      VBRMOSRegionGetPythonCmd() viewer helpFile topic lang)
        when(and(stringp(extraArgs) strlen(extraArgs) > 0)
          cmd = strcat(cmd " " extraArgs)
        )
        proc = car(errset(ipcBeginProcess(cmd "" nil nil 'VBRMOSRegionOnHelpViewerExit) nil))
        when(proc
          VBRMOSRegionHelpProc = proc
        )
        not(null(proc))
      )
      nil
    )
  )
)

procedure(VBRMOSRegionReportSetHelpTopic(topic)
  let((txt)
    VBRMOSRegionHelpTopic = topic
    txt = VBRMOSRegionReportHelpContentEN(topic)
    when(and(VBRMOSRegionHelpForm VBRMOSRegionHelpForm~>VBRMOSRegionHelpText2)
      VBRMOSRegionHelpForm~>VBRMOSRegionHelpText2~>value = txt
    )
    t
  )
)

procedure(VBRMOSRegionReportToggleHelpLang()
  unless(VBRMOSRegionReportLaunchGTKHelp(or(VBRMOSRegionHelpTopic "guide") "zh")
    printf("[MOS region report] external Chinese Help viewer not found; see HELP_CN.md in package directory.\n")
  )
  t
)

procedure(VBRMOSRegionReportShowNativeHelp(@optional (topic "guide"))
  let((txt bGuide bWarn bExpr bFilter bLang bClose textField rowNav rowBot layout
       initW initH scr scrW scrH shown)
    VBRMOSRegionHelpTopic = topic
    txt = VBRMOSRegionReportHelpContentEN(topic)
    shown = nil
    when(and(VBRMOSRegionHelpForm
             car(errset(VBRMOSRegionHelpForm~>VBRMOSRegionHelpText2 nil)))
      errset(VBRMOSRegionHelpForm~>VBRMOSRegionHelpText2~>value = txt nil)
      when(car(errset(hiDisplayForm(VBRMOSRegionHelpForm) nil))
        shown = t
      )
    )
    unless(shown
      when(VBRMOSRegionHelpForm
        errset(hiFormDone(VBRMOSRegionHelpForm) nil)
        VBRMOSRegionHelpForm = nil
      )
      bGuide = hiCreateButton(
        ?name 'VBRMOSRegionHelpBtnGuide2
        ?buttonText "1. Quick Guide"
        ?callback "VBRMOSRegionReportSetHelpTopic(\"guide\")")
      bWarn = hiCreateButton(
        ?name 'VBRMOSRegionHelpBtnWarn2
        ?buttonText "2. WARN Rules"
        ?callback "VBRMOSRegionReportSetHelpTopic(\"warn\")")
      bExpr = hiCreateButton(
        ?name 'VBRMOSRegionHelpBtnExpr2
        ?buttonText "3. Custom Expr"
        ?callback "VBRMOSRegionReportSetHelpTopic(\"expr\")")
      bFilter = hiCreateButton(
        ?name 'VBRMOSRegionHelpBtnFilter2
        ?buttonText "4. Filters & API"
        ?callback "VBRMOSRegionReportSetHelpTopic(\"filter\")")
      bLang = hiCreateButton(
        ?name 'VBRMOSRegionHelpBtnLang2
        ?buttonText "Open Chinese (CN)"
        ?callback "VBRMOSRegionReportToggleHelpLang()")
      bClose = hiCreateButton(
        ?name 'VBRMOSRegionHelpBtnClose2
        ?buttonText "Close"
        ?callback "VBRMOSRegionReportCloseHelp()")
      textField = hiCreateMLTextField(
        ?name 'VBRMOSRegionHelpText2
        ?value txt
        ?editable nil
        ?hasVerticalScrollbar t
        ?hasHorizontalScrollbar t)
      scr = when(isCallable('hiGetMaxScreenCoords)
              car(errset(hiGetMaxScreenCoords() nil)))
      scrW = if(and(listp(scr) numberp(car(scr)) car(scr) > 400) car(scr) 1280)
      scrH = if(and(listp(scr) numberp(cadr(scr)) cadr(scr) > 300) cadr(scr) 800)
      initW = min(840 max(620 scrW - 96))
      initH = min(680 max(500 scrH - 64))
      if(and(isCallable('hiCreateLayoutForm)
             isCallable('hiCreateVerticalBoxLayout)
             isCallable('hiCreateHorizontalBoxLayout))
        progn(
          rowNav = hiCreateHorizontalBoxLayout(
            'VBRMOSRegionHelpRowNav2
            ?spacing 6
            ?items list(
              list(bGuide  'stretch 1)
              list(bWarn   'stretch 1)
              list(bExpr   'stretch 1)
              list(bFilter 'stretch 1)
              list(bLang   'stretch 1)))
          rowBot = hiCreateHorizontalBoxLayout(
            'VBRMOSRegionHelpRowBot2
            ?spacing 6
            ?items list(
              list(bClose 'stretch 1)))
          layout = hiCreateVerticalBoxLayout(
            'VBRMOSRegionHelpMain2
            ?margins list(8 8 8 8)
            ?spacing 6
            ?items list(
              list(rowNav    'stretch 0)
              list(textField 'stretch 1)
              list(rowBot    'stretch 0)))
          VBRMOSRegionHelpForm = hiCreateLayoutForm(
            'VBRMOSRegionHelpForm2
            "MOS DC Region Report - Help & Usage Guide"
            layout
            ?buttonLayout 'Empty
            ?dialogStyle 'modeless
            ?initialSize list(initW initH)
            ?minSize list(520 340)
            ?sizePolicy 'expanding)
        )
        progn(
          VBRMOSRegionHelpForm = hiCreateAppForm(
            ?name 'VBRMOSRegionHelpForm2
            ?fields list(
              list(bGuide    10:8   145:28)
              list(bWarn    163:8   145:28)
              list(bExpr    316:8   145:28)
              list(bFilter  469:8   145:28)
              list(bLang    622:8   128:28)
              list(textField 10:44  740:440)
              list(bClose   320:494 120:28))
            ?initialSize list(initW initH)
            ?buttonLayout 'Empty
            ?dontBlock t)
          hiSetFormName(VBRMOSRegionHelpForm "MOS DC Region Report - Help & Usage Guide")
        )
      )
      hiDisplayForm(VBRMOSRegionHelpForm)
      hiSetFormSize(VBRMOSRegionHelpForm list(initW initH))
      VBRMOSRegionHelpTextField = or(VBRMOSRegionHelpForm~>VBRMOSRegionHelpText2 textField)
    )
    t
  )
)

procedure(VBRMOSRegionReportShowHelp(@optional (topic "guide") (lang nil))
  let((useLang)
    VBRMOSRegionHelpTopic = topic
    useLang = if(stringp(lang) then lang else or(VBRMOSRegionHelpLang "zh"))
    when(stringp(lang) VBRMOSRegionHelpLang = lang)
    /* For Chinese Help (default), launch the external UTF-8 viewer (GTK3/Qt/Tk/
     * zenity) so CJK glyphs render crisply even when Virtuoso runs under
     * LC_ALL=C.  If launching fails or exits non-zero, VBRMOSRegionOnHelpViewerExit
     * automatically falls back to Virtuoso's built-in Help dialog. */
    if(and(equal(useLang "zh")
           VBRMOSRegionReportLaunchGTKHelp(topic "zh"))
      t
      VBRMOSRegionReportShowNativeHelp(topic)
    )
  )
)

procedure(VBRMOSRegionReportCloseTable()
  VBRMOSRegionReportCloseHelp()
  when(VBRMOSRegionReportFilterForm
    errset(hiFormDone(VBRMOSRegionReportFilterForm))
    VBRMOSRegionReportFilterForm = nil
  )
  when(VBRMOSRegionReportForm
    /* The form may already be invalid after a SKILL reload or window close. */
    errset(hiFormDone(VBRMOSRegionReportForm))
    VBRMOSRegionReportForm = nil
  )
  VBRMOSRegionReportMinimized = nil
  t
)

procedure(VBRMOSRegionReportShowTable(outDir)
  prog((csv rows choices headers openBtn closeBtn title cornerChoices
        statusChoices modelChoices regionChoices ruleChoices opChoices
        applyBtn resetBtn issuesBtn flagBtn loadAdeBtn minBtn maxBtn restoreBtn
        helpGuideBtn helpWarnBtn helpExprBtn helpFilterBtn helpBarLabel
        cornerField statusField hierarchyField excludeField ruleField opField
        marginField exprField modelField regionField historyField historyChoices
        historyValue sourceLabel summaryLabel reportTable activeSess availHist
        initSz initW initH rowHelpMenu rowAde rowFilter1 rowMargin rowFilter2
        rowSummary rowActions mainLayout marginStr ruleVal opVal exprVal)
    csv = strcat(outDir "/mos_regions.csv")
    VBRMOSRegionPopupOutDir = outDir
    unless(isFile(csv)
      warn("VBR MOS report: CSV not found: %s\n" csv)
      return(nil)
    )
    rows = VBRMOSRegionReportReadRows(csv)
    choices = rows
    /* IC617 native sortable headers: NMOS/PMOS Type + unified SI scientific notation. */
    headers = list(list("Status" 48 'left 'string t nil nil)
                   list("Corner" 104 'left 'string t nil nil)
                   list("Hierarchy / device" 155 'left 'string t nil nil)
                   list("Model" 46 'left 'string t nil nil)
                   list("Type" 46 'left 'string t nil nil)
                   list("Region" 44 'right 'int t nil nil)
                   list("Margin(V)" 76 'right 'scientific t nil nil)
                   list("Ids" 74 'right 'scientific t nil nil)
                   list("Vgs" 68 'right 'scientific t nil nil)
                   list("Vds" 68 'right 'scientific t nil nil)
                   list("Vth" 68 'right 'scientific t nil nil)
                   list("Vdsat" 68 'right 'scientific t nil nil)
                   list("Gm" 70 'right 'scientific t nil nil)
                   list("Gds" 70 'right 'scientific t nil nil)
                   list("Gm/Id" 58 'right 'scientific t nil nil))
    when(VBRMOSRegionReportForm
      /* Avoid a stale-form error from blocking schematic operations. */
      errset(hiFormDone(VBRMOSRegionReportForm))
      VBRMOSRegionReportForm = nil
    )
    when(VBRMOSRegionReportFilterForm
      /* Legacy separate filter form is retired; close if still open. */
      errset(hiFormDone(VBRMOSRegionReportFilterForm))
      VBRMOSRegionReportFilterForm = nil
    )
    VBRMOSRegionReportMinimized = nil
    VBRMOSRegionReportAllRows = rows
    VBRMOSRegionReportRows = rows
    VBRMOSRegionReportSelectedRow = nil

    /* Discover any open ADE XL / Maestro session histories for the top bar,
     * preserving an explicitly selected active session when it is still open. */
    activeSess = if(VBRMOSRegionIsADESessionOpen(VBRMOSRegionActiveSession)
                   VBRMOSRegionActiveSession
                   VBRMOSRegionFindActiveADESession())
    availHist = when(activeSess VBRMOSRegionListHistories(activeSess))
    when(availHist
      VBRMOSRegionActiveSession = activeSess
      VBRMOSRegionActiveHistories = availHist
    )
    historyChoices = if(VBRMOSRegionActiveHistories
                       VBRMOSRegionActiveHistories
                       list("(none)"))
    historyValue = if(and(VBRMOSRegionActiveHistory
                          member(VBRMOSRegionActiveHistory historyChoices))
                     VBRMOSRegionActiveHistory
                     car(historyChoices))

    cornerChoices = cons("All corners" VBRMOSRegionReportUniqueStrings(rows 1))
    statusChoices = list("All" "FLAG+WARN" "FLAG" "WARN" "OK")
    modelChoices = cons("All" VBRMOSRegionReportUniqueStrings(rows 3))
    regionChoices = cons("All" VBRMOSRegionReportUniqueStrings(rows 5))
    ruleChoices = list("|Vds|-|Vdsat|(V)" "|Vds|-|Vov|(V)"
                       "|Vgs|-|Vth|(V)" "|Vds|/|Vdsat|"
                       "gm/Id(1/V)" "Custom")
    opChoices = list("<" "<=" ">" ">=")
    ruleVal = if(member(VBRMOSRegionReportMarginRule ruleChoices)
                VBRMOSRegionReportMarginRule
                "|Vds|-|Vdsat|(V)")
    opVal = if(member(VBRMOSRegionReportMarginOp opChoices)
              VBRMOSRegionReportMarginOp
              "<")
    marginStr = sprintf(nil "%.3e"
                  if(numberp(VBRMOSRegionReportMarginMV) then float(VBRMOSRegionReportMarginMV) else 0.05))
    exprVal = if(stringp(VBRMOSRegionReportMarginExpr) then VBRMOSRegionReportMarginExpr else "")

    helpBarLabel = hiCreateLabel(
      ?name 'VBRMOSRegionHelpBarLabel2
      ?labelText "Help:")
    helpGuideBtn = hiCreateButton(
      ?name 'VBRMOSRegionHelpMenuGuide2
      ?buttonText "Quick Guide"
      ?callback "VBRMOSRegionReportShowHelp(\"guide\")")
    helpWarnBtn = hiCreateButton(
      ?name 'VBRMOSRegionHelpMenuWarn2
      ?buttonText "WARN Rules"
      ?callback "VBRMOSRegionReportShowHelp(\"warn\")")
    helpExprBtn = hiCreateButton(
      ?name 'VBRMOSRegionHelpMenuExpr2
      ?buttonText "Custom Expr"
      ?callback "VBRMOSRegionReportShowHelp(\"expr\")")
    helpFilterBtn = hiCreateButton(
      ?name 'VBRMOSRegionHelpMenuFilter2
      ?buttonText "Filters & CIW API"
      ?callback "VBRMOSRegionReportShowHelp(\"filter\")")
    historyField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportHistoryField2
      ?prompt "ADE History"
      ?choices historyChoices
      ?value historyValue
      ?callback "VBRMOSRegionReportOnHistoryChange()")
    loadAdeBtn = hiCreateButton(
      ?name 'VBRMOSRegionLoadAdeButton2
      ?buttonText "Load ADE/Maestro History"
      ?callback "VBRMOSRegionReportLoadSelectedADE()")
    sourceLabel = hiCreateLabel(
      ?name 'VBRMOSRegionSourceLabel2
      ?labelText strcat("Source: " if(VBRMOSRegionActiveSourceLabel
                                      VBRMOSRegionActiveSourceLabel
                                      outDir)))
    cornerField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportCornerField2
      ?prompt "Corner"
      ?choices cornerChoices
      ?value "All corners"
      ?callback "VBRMOSRegionReportApplyFilters()")
    statusField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportStatusField2
      ?prompt "Status"
      ?choices statusChoices
      ?value "All"
      ?callback "VBRMOSRegionReportApplyFilters()")
    modelField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportModelField2
      ?prompt "Model"
      ?choices modelChoices
      ?value "All"
      ?callback "VBRMOSRegionReportApplyFilters()")
    regionField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportRegionField2
      ?prompt "Region"
      ?choices regionChoices
      ?value "All"
      ?callback "VBRMOSRegionReportApplyFilters()")
    ruleField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportRuleField2
      ?prompt "WARN Rule"
      ?choices ruleChoices
      ?value ruleVal
      ?callback "VBRMOSRegionReportOnRuleChange()")
    opField = hiCreateCyclicField(
      ?name 'VBRMOSRegionReportOpField2
      ?prompt "Op"
      ?choices opChoices
      ?value opVal
      ?callback "VBRMOSRegionReportApplyFilters()")
    marginField = hiCreateStringField(
      ?name 'VBRMOSRegionReportMarginField2
      ?prompt "Thresh"
      ?value marginStr
      ?callback "VBRMOSRegionReportApplyFilters()")
    exprField = hiCreateStringField(
      ?name 'VBRMOSRegionReportExprField2
      ?prompt "Custom Expr"
      ?value exprVal
      ?callback "VBRMOSRegionReportOnExprChange()")
    hierarchyField = hiCreateStringField(
      ?name 'VBRMOSRegionReportHierarchyField2
      ?prompt "Include"
      ?value ""
      ?callback "VBRMOSRegionReportApplyFilters()")
    excludeField = hiCreateStringField(
      ?name 'VBRMOSRegionReportExcludeField2
      ?prompt "Exclude"
      ?value ""
      ?callback "VBRMOSRegionReportApplyFilters()")
    applyBtn = hiCreateButton(
      ?name 'VBRMOSRegionApplyButton2
      ?buttonText "Apply"
      ?callback "VBRMOSRegionReportApplyFilters()")
    resetBtn = hiCreateButton(
      ?name 'VBRMOSRegionResetButton2
      ?buttonText "Reset"
      ?callback "VBRMOSRegionReportResetFilters()")
    issuesBtn = hiCreateButton(
      ?name 'VBRMOSRegionIssuesButton2
      ?buttonText "FLAG + WARN"
      ?callback "VBRMOSRegionReportQuickIssues()")
    flagBtn = hiCreateButton(
      ?name 'VBRMOSRegionFlagButton2
      ?buttonText "Only FLAG"
      ?callback "VBRMOSRegionReportQuickFlag()")
    summaryLabel = hiCreateLabel(
      ?name 'VBRMOSRegionSummaryLabel2
      ?labelText VBRMOSRegionReportSummaryText(rows rows))
    reportTable = hiCreateReportField(
      ?name 'VBRMOSRegionReportTable2
      ?headers headers
      ?choices choices
      ?selectMode 'single
      ?callback 'VBRMOSRegionReportTableChanged)
    openBtn = hiCreateButton(
      ?name 'VBRMOSRegionOpenButton2
      ?buttonText "Open / Highlight selected"
      ?callback "VBRMOSRegionReportOpenSelected()")
    closeBtn = hiCreateButton(
      ?name 'VBRMOSRegionCloseButton2
      ?buttonText "Close"
      ?callback "VBRMOSRegionReportCloseTable()")
    minBtn = hiCreateButton(
      ?name 'VBRMOSRegionMinButton2
      ?buttonText "Minimize"
      ?callback "VBRMOSRegionReportMinimize()")
    maxBtn = hiCreateButton(
      ?name 'VBRMOSRegionMaxButton2
      ?buttonText "Maximize"
      ?callback "VBRMOSRegionReportMaximize()")
    restoreBtn = hiCreateButton(
      ?name 'VBRMOSRegionRestoreButton2
      ?buttonText "Restore"
      ?callback "VBRMOSRegionReportRestore()")
    title = strcat("MOS DC operating regions  -  "
                   if(VBRMOSRegionActiveSourceLabel
                      VBRMOSRegionActiveSourceLabel
                      outDir))
    initSz = VBRMOSRegionReportPreferredSize(nil)
    initW = car(initSz)
    initH = cadr(initSz)
    /* Adaptive responsive single-window layout: every row of buttons, filters,
     * customizable WARN rule/expression, whitelist/blacklist, and table resizes
     * cleanly with the window. */
    if(and(isCallable('hiCreateLayoutForm)
           isCallable('hiCreateVerticalBoxLayout)
           isCallable('hiCreateHorizontalBoxLayout))
      progn(
        rowHelpMenu = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowHelpMenu2
          ?spacing 6
          ?items list(
            list(helpBarLabel  'stretch 0)
            list(helpGuideBtn  'stretch 1)
            list(helpWarnBtn   'stretch 1)
            list(helpExprBtn   'stretch 1)
            list(helpFilterBtn 'stretch 1)))
        rowAde = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowAde2
          ?spacing 6
          ?items list(
            list(historyField 'stretch 2)
            list(loadAdeBtn   'stretch 2)
            list(sourceLabel  'stretch 3)))
        rowFilter1 = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowFilter1_2
          ?spacing 6
          ?items list(
            list(cornerField  'stretch 3)
            list(statusField  'stretch 2)
            list(modelField   'stretch 1)
            list(regionField  'stretch 1)))
        rowMargin = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowMargin2
          ?spacing 6
          ?items list(
            list(ruleField    'stretch 2)
            list(opField      'stretch 1)
            list(marginField  'stretch 1)
            list(exprField    'stretch 4)))
        rowFilter2 = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowFilter2_2
          ?spacing 6
          ?items list(
            list(hierarchyField 'stretch 2)
            list(excludeField   'stretch 2)
            list(applyBtn       'stretch 1)
            list(resetBtn       'stretch 1)
            list(issuesBtn      'stretch 1)
            list(flagBtn        'stretch 1)))
        rowSummary = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowSummary2
          ?spacing 6
          ?items list(
            list(summaryLabel 'stretch 1)))
        rowActions = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowActions2
          ?spacing 6
          ?items list(
            list(openBtn    'stretch 2)
            list(closeBtn   'stretch 1)
            list(minBtn     'stretch 1)
            list(maxBtn     'stretch 1)
            list(restoreBtn 'stretch 1)))
        mainLayout = hiCreateVerticalBoxLayout(
          'VBRMOSRegionMainLayout2
          ?margins list(8 8 8 8)
          ?spacing 5
          ?items list(
            list(rowHelpMenu 'stretch 0)
            list(rowAde      'stretch 0)
            list(rowFilter1  'stretch 0)
            list(rowMargin   'stretch 0)
            list(rowFilter2  'stretch 0)
            list(rowSummary  'stretch 0)
            list(reportTable 'stretch 1)
            list(rowActions  'stretch 0)))
        VBRMOSRegionReportForm = hiCreateLayoutForm(
          'VBRMOSRegionReportForm2
          title
          mainLayout
          ?buttonLayout 'Empty
          ?dialogStyle 'modeless
          ?initialSize list(initW initH)
          ?minSize list(680 440)
          ?sizePolicy 'expanding)
      )
      progn(
        VBRMOSRegionReportForm = hiCreateAppForm(
          ?name 'VBRMOSRegionReportForm2
          ?fields list(
            list(helpBarLabel   10:8     45:24)
            list(helpGuideBtn   60:6    130:26)
            list(helpWarnBtn   198:6    165:26)
            list(helpExprBtn   371:6    130:26)
            list(helpFilterBtn 509:6    155:26)
            list(historyField   10:38   290:28 82)
            list(loadAdeBtn    310:38   245:28)
            list(sourceLabel   565:40   685:24)
            list(cornerField    10:72   290:28 52)
            list(statusField   310:72   200:28 48)
            list(modelField    520:72   150:28 45)
            list(regionField   680:72   145:28 50)
            list(ruleField      10:106  250:28 74)
            list(opField       270:106  105:28 28)
            list(marginField   385:106  140:28 52)
            list(exprField     535:106  600:28 84)
            list(hierarchyField 10:140  270:28 54)
            list(excludeField  290:140  270:28 56)
            list(applyBtn      570:140   90:28)
            list(resetBtn      670:140   90:28)
            list(issuesBtn     770:140  125:28)
            list(flagBtn       905:140  110:28)
            list(summaryLabel   10:174 1230:22)
            list(reportTable    10:200 1240:476)
            list(openBtn        10:686  220:30)
            list(closeBtn      245:686   95:30)
            list(minBtn        355:686  100:30)
            list(maxBtn        470:686  100:30)
            list(restoreBtn    585:686  100:30))
          ?initialSize list(initW initH)
          ?buttonLayout 'Empty
          ?dontBlock t)
        hiSetFormName(VBRMOSRegionReportForm title)
      )
    )
    hiDisplayForm(VBRMOSRegionReportForm)
    hiSetFormSize(VBRMOSRegionReportForm list(initW initH))
    /* Bind field handles AFTER hiDisplayForm so IC617 hiCreateLayoutForm
     * has realized its live Qt widgets (accessing/mutating choices prior to
     * realization can crash IC617). */
    VBRMOSRegionReportHistoryField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportHistoryField2 historyField)
    VBRMOSRegionReportCornerField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportCornerField2 cornerField)
    VBRMOSRegionReportStatusField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportStatusField2 statusField)
    VBRMOSRegionReportHierarchyField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportHierarchyField2 hierarchyField)
    VBRMOSRegionReportExcludeField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportExcludeField2 excludeField)
    VBRMOSRegionReportRuleField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportRuleField2 ruleField)
    VBRMOSRegionReportOpField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportOpField2 opField)
    VBRMOSRegionReportMarginField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportMarginField2 marginField)
    VBRMOSRegionReportExprField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportExprField2 exprField)
    VBRMOSRegionReportModelField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportModelField2 modelField)
    VBRMOSRegionReportRegionField = or(VBRMOSRegionReportForm~>VBRMOSRegionReportRegionField2 regionField)
    VBRMOSRegionReportSummaryLabel = or(VBRMOSRegionReportForm~>VBRMOSRegionSummaryLabel2 summaryLabel)
    VBRMOSRegionReportTable = or(VBRMOSRegionReportForm~>VBRMOSRegionReportTable2 reportTable)
    printf("[MOS region report] unified adaptive table displayed (%dx%d): %d MOS rows\n"
           initW initH length(rows))
    return(t)
  )
)

/* Toolbar entry point.  Accepts the explicit window whose MOS button was
 * clicked so every window (ADE XL, Maestro, ADE L, Schematic) routes reliably
 * regardless of focus order. */
procedure(VBRMOSRegionReportToolbarOpen(@optional (clickedWin nil))
  let((win adeSess adelSess cv lib cell matchedAde matchedAdel selHist outDir)
    win = or(clickedWin car(errset(hiGetCurrentWindow() nil)))
    adeSess = VBRMOSRegionGetWindowADESession(win)
    adelSess = unless(adeSess VBRMOSRegionGetWindowADELSession(win))
    cond(
      /* 1. Clicked on an ADE XL or Maestro window: always load its selected/latest history. */
      (adeSess
        VBRMOSRegionReportFromADE(adeSess nil nil)
      )
      /* 2. Clicked on an ADE L / Test Editor window: load its latest DC op result. */
      (adelSess
        VBRMOSRegionReportFromADEL(adelSess nil)
      )
      /* 3. Clicked on a Schematic (or other) window: prefer a matching open ADE XL /
       *    Maestro / ADE L session so fresh post-DC results are picked up immediately. */
      (t
        cv = when(win win~>cellView)
        lib = when(cv cv~>libName)
        cell = when(cv cv~>cellName)
        matchedAde = VBRMOSRegionFindMatchingADESession(lib cell)
        if(matchedAde
          progn(
            selHist = VBRMOSRegionGetSelectedHistoryName(matchedAde)
            if(and(VBRMOSRegionReportForm
                   VBRMOSRegionReportMinimized
                   equal(matchedAde VBRMOSRegionActiveSession)
                   equal(selHist VBRMOSRegionActiveHistory))
              VBRMOSRegionReportShowHidden()
              VBRMOSRegionReportFromADE(matchedAde selHist nil)
            )
          )
          progn(
            matchedAdel = VBRMOSRegionFindMatchingADELSession(lib cell)
            if(matchedAdel
              VBRMOSRegionReportFromADEL(matchedAdel nil)
              if(and(VBRMOSRegionReportForm VBRMOSRegionReportMinimized)
                VBRMOSRegionReportShowHidden()
                progn(
                  outDir = VBRMOSRegionPopupOutDir
                  unless(outDir
                    outDir = getShellEnvVar("VBR_MOS_REGION_REPORT_DIR")
                  )
                  unless(outDir
                    outDir = "/tmp/vbr_mos_report"
                  )
                  if(isFile(strcat(outDir "/mos_regions.csv"))
                    VBRMOSRegionReportShowTable(outDir)
                    warn("VBR MOS report: no open ADE session and no mos_regions.csv in %s\n" outDir)
                  )
                )
              )
            )
          )
        )
      )
    )
    t
  )
)

/* Install a dedicated per-window MOS toolbar on every Schematic, ADE XL,
 * Maestro, and ADE L window.  Using one toolbar/action per window avoids
 * cross-window Qt toolbar stealing and binds each button to its own window. */
procedure(VBRMOSRegionReportInstallToolbar()
  let((installed newlyInstalled iconPath tb isTarget winNum tbName actName
       winTb winAct hasWinTb)
    installed = nil
    newlyInstalled = nil
    unless(VBRMOSRegionToolbarIcon
      iconPath = VBRMOSRegionGetIconPath()
      when(iconPath
        VBRMOSRegionToolbarIcon = car(errset(hiLoadIconFile(iconPath 16 16) nil))
      )
    )
    foreach(candidate hiGetWindowList()
      /* Clean up any accidentally placed toolbar on CIW (window 1). */
      when(equal(candidate~>windowNum 1)
        foreach(tb hiGetWindowToolbars(candidate)
          let((tbStr)
            tbStr = sprintf(nil "%L" tb)
            when(rexMatchp("^VBRMOSRegionToolbar" tbStr)
              errset(hiHideToolbar(tb) nil)
              errset(hiDeleteToolbar(candidate stringToSymbol(tbStr)) nil)
            )
          )
        )
      )
      isTarget = and(
        not(equal(candidate~>windowNum 1))
        or(
          and(candidate~>cellView equal(candidate~>cellView~>viewName "schematic"))
          not(null(VBRMOSRegionGetWindowADESession(candidate)))
          not(null(VBRMOSRegionGetWindowADELSession(candidate)))
        )
      )
      when(isTarget
        winNum = candidate~>windowNum
        when(numberp(winNum)
          tbName = stringToSymbol(sprintf(nil "VBRMOSRegionToolbar_%d" winNum))
          actName = stringToSymbol(sprintf(nil "VBRMOSRegionToolbarAction_%d" winNum))
          hasWinTb = nil
          foreach(tb hiGetWindowToolbars(candidate)
            /* Remove legacy shared toolbar so each window owns its own instance. */
            when(or(equal(tb VBRMOSRegionToolbar)
                    equal(tb quote(VBRMOSRegionToolbar))
                    equal(sprintf(nil "%L" tb) "VBRMOSRegionToolbar"))
              errset(hiDeleteToolbar(candidate 'VBRMOSRegionToolbar) nil)
            )
            when(or(equal(tb tbName)
                    equal(sprintf(nil "%L" tb) symbolToString(tbName)))
              if(hasWinTb
                errset(hiDeleteToolbar(candidate tbName) nil)
                hasWinTb = t
              )
            )
          )
          unless(hasWinTb
            winAct = hiCreateAction(
              ?name actName
              ?icon VBRMOSRegionToolbarIcon
              ?iconText "MOS"
              ?callback sprintf(nil "VBRMOSRegionReportToolbarOpen(window(%d))" winNum))
            winTb = hiCreateToolbar(
              ?name tbName
              ?title "MOS DC Region Report"
              ?toolButtonStyle 'textBesideIcon
              ?toolTip "Show MOS DC operating regions (one-click from ADE XL / Maestro / ADE L / Schematic)"
              ?items list(winAct))
            hiPlaceToolbar(candidate winTb 'top)
            hiShowToolbar(winTb)
            installed = t
            newlyInstalled = t
          )
        )
      )
    )
    unless(VBRMOSRegionToolbarWatchArmed
      VBRMOSRegionToolbarWatchArmed = t
      hiRegTimer("VBRMOSRegionReportToolbarPoll()" 20)
    )
    when(newlyInstalled
      printf("[MOS region report] toolbar installed on schematic / ADE XL / Maestro / ADE L windows\n")
    )
    installed
  )
)

procedure(VBRMOSRegionReportToolbarPoll()
  VBRMOSRegionReportInstallToolbar()
  hiRegTimer("VBRMOSRegionReportToolbarPoll()" 20)
  t
)

procedure(VBRMOSRegionReportPopupArm(outDir)
  VBRMOSRegionPopupOutDir = outDir
  VBRMOSRegionPopupShown = nil
  hiRegTimer("VBRMOSRegionReportPopupPoll()" 2)
  printf("[MOS region report] native Virtuoso popup armed\n")
  t
)

procedure(VBRMOSRegionReportPopupPoll()
  let((summary pidFile port line body)
    summary = strcat(VBRMOSRegionPopupOutDir "/mos_regions_summary.txt")
    pidFile = strcat(VBRMOSRegionPopupOutDir "/.mos_region_watch.pid")
    unless(VBRMOSRegionPopupShown
      when(isFile(summary)
        /* Wait until the external watcher has finished writing the report. */
        unless(isFile(pidFile)
          body = ""
          port = infile(summary)
          when(port
            while(gets(line port)
              body = strcat(body line "\n")
            )
            close(port)
          )
          VBRMOSRegionPopupShown = t
          if(isCallable('hiCreateReportField)
            VBRMOSRegionReportShowTable(VBRMOSRegionPopupOutDir)
            printf("[MOS region report] table unavailable; summary:\n%s\n" body)
          )
        )
      )
    )
    unless(VBRMOSRegionPopupShown
      hiRegTimer("VBRMOSRegionReportPopupPoll()" 2)
    )
    t
  )
)

procedure(VBRMOSRegionReportStopWatch(outDir)
  prog((pidFile cmd)
    pidFile = strcat(outDir "/.mos_region_watch.pid")
    unless(isFile(pidFile)
      printf("[MOS region report] no watcher pid file: %s\n" pidFile)
      return(nil)
    )
    cmd = strcat("kill $(cat \"" pidFile "\") >/dev/null 2>&1")
    system(cmd)
    system(strcat("rm -f \"" pidFile "\""))
    printf("[MOS region report] watcher stopped\n")
    return(t)
  )
)


procedure(VBRMOSRegionReportOpen(@optional (outDir nil))
  if(and(stringp(outDir) strlen(outDir) > 0 isFile(strcat(outDir "/mos_regions.csv")))
    VBRMOSRegionReportShowTable(outDir)
    VBRMOSRegionReportToolbarOpen(nil)
  )
)

procedure(VBRMOSRegionReportHelp()
  let((script)
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    printf("\n=== Virtuoso MOS DC Region Report (UI Button Edition) ===\n")
    printf("  Package   : %s\n" or(VBRMOSRegionPackageDir "(auto-detect failed; use VBRMOSRegionSetPackageDir)"))
    printf("  Parser    : %s (%s)\n" script if(VBRMOSRegionFileReadableP(script) "OK" "NOT FOUND"))
    printf("  UI Entry 1: Click top toolbar 'MOS' button in Maestro / ADE XL / ADE L / Schematic\n")
    printf("  UI Entry 2: Right-click any History in ADE XL/Maestro Data View -> 'MOS DC Region Report'\n")
    printf("  UI Entry 3: Use 'ADE History' dropdown & 'Load ADE/Maestro History' button inside report window\n")
    printf("  CIW Entry : VBRMOSRegionReportOpen() / VBRMOSRegionReportFromADE() / VBRMOSRegionReport(dcop outDir)\n")
    printf("=========================================================\n")
    t
  )
)

/* One-time load entry point: install on current schematics and keep the
 * background installer armed for schematics opened later. */
VBRMOSRegionReportInstallToolbar()



VBRMOSRegionReportHelp()
