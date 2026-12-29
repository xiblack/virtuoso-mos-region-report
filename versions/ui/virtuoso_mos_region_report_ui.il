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
unless(boundp('VBRMOSRegionReportFilterForm) VBRMOSRegionReportFilterForm = nil)
unless(boundp('VBRMOSRegionReportTable) VBRMOSRegionReportTable = nil)
unless(boundp('VBRMOSRegionReportRows) VBRMOSRegionReportRows = nil)
unless(boundp('VBRMOSRegionReportAllRows) VBRMOSRegionReportAllRows = nil)
unless(boundp('VBRMOSRegionReportSelectedRow) VBRMOSRegionReportSelectedRow = nil)
VBRMOSRegionReportCornerField = nil
VBRMOSRegionReportStatusField = nil
VBRMOSRegionReportHierarchyField = nil
VBRMOSRegionReportModelField = nil
VBRMOSRegionReportRegionField = nil
VBRMOSRegionReportSummaryLabel = nil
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

/* Test real open() readability (not only stat/isFile), because Docker Desktop
 * FUSE mounts can return a cached stat() entry while open() fails with ENOENT.
 * If open() fails on a path, refresh its parent directory via getDirFiles()
 * once before giving up and moving to the next candidate. */
procedure(VBRMOSRegionParentDir(path)
  let((parts rev)
    when(stringp(path)
      parts = parseString(path "/")
      when(length(parts) >= 2
        rev = reverse(cdr(reverse(parts)))
        strcat("/" buildString(rev "/"))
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

procedure(VBRMOSRegionGetScriptPath(@optional (scriptName "report_mos_regions.py"))
  let((envDir candidates)
    envDir = getShellEnvVar("VBR_MOS_REGION_SKILL_DIR")
    let((homeDir)
      homeDir = or(car(errset(simplifyFilename("~/.vbr_mos_region_report") nil))
                   strcat(or(getShellEnvVar("HOME") "/tmp") "/.vbr_mos_region_report"))
      candidates = list(
        when(and(stringp(envDir) strlen(envDir) > 0)
          strcat(envDir "/scripts/" scriptName))
        strcat(homeDir "/scripts/" scriptName)
        strcat(getWorkingDir() "/scripts/" scriptName)
      )
      or(VBRMOSRegionFindReadableFile(candidates)
         strcat(homeDir "/scripts/" scriptName))
    )
  )
)

procedure(VBRMOSRegionGetIconPath()
  let((envDir)
    envDir = getShellEnvVar("VBR_MOS_REGION_SKILL_DIR")
    let((homeDir)
      homeDir = or(car(errset(simplifyFilename("~/.vbr_mos_region_report") nil))
                   strcat(or(getShellEnvVar("HOME") "/tmp") "/.vbr_mos_region_report"))
      VBRMOSRegionFindReadableFile(list(
        when(and(stringp(envDir) strlen(envDir) > 0)
          strcat(envDir "/assets/mos_region.xpm"))
        when(and(stringp(envDir) strlen(envDir) > 0)
          strcat(envDir "/mos_region.xpm"))
        strcat(homeDir "/assets/mos_region.xpm")
        strcat(homeDir "/mos_region.xpm")
      ))
    )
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
         * with EINTR (-1) before python3 finishes. */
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
  let((script cmd rc)
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    unless(isFile(dcopInfo)
      error("VBRMOSRegionReport: dcOpInfo file not found: %s\n" dcopInfo)
    )
    unless(isDir(outDir)
      system(strcat("mkdir -p \"" outDir "\""))
    )
    cmd = sprintf(nil "python3 \"%s\" \"%s\" -o \"%s\"" script dcopInfo outDir)
    rc = VBRMOSRegionRunParserCmd(cmd outDir dcopInfo)
    printf("[MOS region report] CSV : %s/mos_regions.csv\n" outDir)
    printf("[MOS region report] JSON: %s/mos_regions.json\n" outDir)
    printf("[MOS region report] HTML: %s/mos_regions.html\n" outDir)
    printf("[MOS region report] Filter: HTML opens with region != 2 visible\n")
    rc == 0
  )
)

procedure(VBRMOSRegionReportFromRun(runDir outDir)
  VBRMOSRegionReport(strcat(runDir "/run.raw/dcOpInfo.info") outDir)
)

procedure(VBRMOSRegionReportAuto(runRoot outDir)
  let((script cmd rc cv lib cell)
    script = VBRMOSRegionGetScriptPath("report_mos_regions.py")
    cv = geGetEditCellView()
    when(cv
      lib = cv~>libName
      cell = cv~>cellName
      printf("[MOS region report] current cellview: %s/%s/%s\n" lib cell cv~>viewName)
    )
    cmd = sprintf(nil "python3 \"%s\" --run-root \"%s\" -o \"%s\"" script runRoot outDir)
    printf("[MOS region report] selecting newest dcOpInfo.info under %s\n" runRoot)
    rc = VBRMOSRegionRunParserCmd(cmd outDir runRoot)
    printf("[MOS region report] report: %s/mos_regions.html\n" outDir)
    /* On a desktop VM, open the report in the default browser if available. */
    system(strcat("(xdg-open \"" outDir "/mos_regions.html\" >/dev/null 2>&1 || open \"" outDir "/mos_regions.html\" >/dev/null 2>&1) &"))
    rc == 0
  )
)

/* Arm this once before starting ADE/Spectre DC.  The watcher ignores the
 * existing result and opens the report after a new dcOpInfo.info is stable. */
procedure(VBRMOSRegionReportWatch(runRoot outDir)
  let((skillDir watcher log cmd rc pidFile proc)
    watcher = VBRMOSRegionGetScriptPath("watch_dc_report.py")
    skillDir = VBRMOSRegionParentDir(VBRMOSRegionParentDir(watcher))
    unless(skillDir skillDir = or(car(errset(simplifyFilename("~/.vbr_mos_region_report") nil)) "/tmp/vbr_mos_region_report"))
    pidFile = strcat(outDir "/.mos_region_watch.pid")
    log = strcat(outDir "/mos_region_watch.log")
    unless(isDir(outDir)
      system(strcat("mkdir -p \"" outDir "\""))
    )
    /* Remove only the previous summary marker.  The new DC run must create
     * a fresh summary before the native Virtuoso popup is shown. */
    system(strcat("rm -f \"" outDir "/mos_regions_summary.txt\""))
    cmd = sprintf(nil "python3 \"%s\" --watch-root \"%s\" --out \"%s\" --skill-dir \"%s\" --pid-file \"%s\"" watcher runRoot outDir skillDir pidFile)
    printf("[MOS region report] arming post-DC popup\n")
    printf("[MOS region report] log: %s\n" log)
    if(isCallable('ipcBeginProcess)
      progn(
        proc = ipcBeginProcess(cmd)
        printf("[MOS region report] watcher started with ipcBeginProcess\n")
        VBRMOSRegionReportPopupArm(outDir)
        t
      )
      progn(
        rc = system(strcat("nohup " cmd " > \"" log "\" 2>&1 &"))
        when(rc != 0
          warn("VBRMOSRegionReportWatch: watcher launch returned status %L\n" rc)
        )
      )
    )
  )
)

/* Read the CSV produced by report_mos_regions.py and build a native Virtuoso
 * report form.  Corner is deliberately the second column so it is immediately
 * visible next to the pass/fail status. */
procedure(VBRMOSRegionReportReadRows(csvFile)
  let((port line fields rows region flag corner)
    rows = nil
    port = infile(csvFile)
    when(port
      gets(line port) /* header */
      while(gets(line port)
        fields = parseString(line ",\r\n")
        when(length(fields) >= 14
          region = nth(4 fields)
          flag = if(atoi(region) == 2 then "OK" else "FLAG")
          corner = if(length(fields) >= 15 then nth(14 fields) else "nominal")
          rows = cons(list(flag corner nth(0 fields) nth(3 fields) atoi(region)
                            atof(nth(5 fields)) atof(nth(6 fields))
                            atof(nth(7 fields)) atof(nth(9 fields))
                            atof(nth(11 fields)) atof(nth(12 fields))
                            atof(nth(13 fields))) rows)
        )
      )
      close(port)
    )
    reverse(rows)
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

procedure(VBRMOSRegionReportTextMatches(text query)
  let((trimmed tokens matched lowText lowTok)
    trimmed = if(stringp(query) then query else "")
    /* Trim whitespace by splitting on spaces/commas; empty query matches all. */
    tokens = parseString(trimmed ", \t")
    if(null(tokens)
      t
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

procedure(VBRMOSRegionReportRowMatches(row status hierarchy model region corner
                                       @optional (scope nil) (cellMode "All cells") (selectedCells nil))
  and(
    or(equal(status "") equal(status "All") equal(status nth(0 row)))
    or(equal(hierarchy "") VBRMOSRegionReportTextMatches(nth(2 row) hierarchy))
    or(equal(model "") equal(model "All") equal(model nth(3 row)))
    or(equal(region "") equal(region "All") equal(region sprintf(nil "%L" nth(4 row))))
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
  let((va vb)
    va = sprintf(nil "%L" nth(VBRMOSRegionReportSortColumn a))
    vb = sprintf(nil "%L" nth(VBRMOSRegionReportSortColumn b))
    if(VBRMOSRegionReportSortAscending
      strcmp(va vb) < 0
      strcmp(va vb) > 0)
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
    labels = list("Status" "Corner" "Hierarchy / device" "Model" "Region"
                  "Ids" "Vgs" "Vds" "Vth" "Gm" "Gds" "Gm/Id")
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

procedure(VBRMOSRegionReportSummaryText(filtered allRows)
  let((shown total flagCount okCount)
    shown = length(filtered)
    total = length(allRows)
    flagCount = length(setof(r filtered equal(nth(0 r) "FLAG")))
    okCount = shown - flagCount
    sprintf(nil "Showing %d / %d rows   |   FLAG (region != 2): %d   |   OK (region == 2): %d"
            shown total flagCount okCount)
  )
)

procedure(VBRMOSRegionReportApplyFilters()
  let((form table statusF hierarchyF modelF regionF cornerF summaryL
       status hierarchy model region corner filtered)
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
    status = if(statusF then statusF~>value else "All")
    hierarchy = if(hierarchyF then hierarchyF~>value else "")
    model = if(modelF then modelF~>value else "All")
    region = if(regionF then regionF~>value else "All")
    corner = if(cornerF then cornerF~>value else "All corners")
    when(equal(status "All") status = "")
    when(equal(model "All") model = "")
    when(equal(region "All") region = "")
    filtered = setof(row VBRMOSRegionReportAllRows
      VBRMOSRegionReportRowMatches(row status hierarchy model region corner))
    VBRMOSRegionReportRows = filtered
    when(VBRMOSRegionReportSortColumn
      VBRMOSRegionReportRows = VBRMOSRegionReportSortRows(VBRMOSRegionReportRows))
    when(table
      VBRMOSRegionReportTable = table
      table~>choices = VBRMOSRegionReportRows
      VBRMOSRegionReportSelectedRow = nil
    )
    when(summaryL
      summaryL~>value = VBRMOSRegionReportSummaryText(VBRMOSRegionReportRows VBRMOSRegionReportAllRows)
    )
    printf("[MOS region report] filters applied: %d / %d rows (corner=%s status=%s model=%s region=%s query=%L)\n"
           length(filtered) length(VBRMOSRegionReportAllRows)
           corner
           if(equal(status "") "All" status)
           if(equal(model "") "All" model)
           if(equal(region "") "All" region)
           hierarchy)
    t
  )
)

procedure(VBRMOSRegionReportResetFilters()
  let((form)
    form = if(VBRMOSRegionReportForm then VBRMOSRegionReportForm else hiGetCurrentForm())
    when(form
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
    )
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
    cmd = sprintf(nil "python3 \"%s\" \"%s\" --design \"%s\" -o \"%s\""
                  script dcopInfo designLabel outDir)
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
    cmd = sprintf(nil "python3 \"%s\" --history-dir \"%s\" --history-name \"%s\" --design \"%s\" -o \"%s\""
                  script histDir resolvedHist designLabel outDir)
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

procedure(VBRMOSRegionReportCloseTable()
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
        statusChoices modelChoices regionChoices applyBtn resetBtn flagBtn
        showAllBtn loadAdeBtn minBtn maxBtn restoreBtn cornerField statusField
        hierarchyField modelField regionField historyField historyChoices
        historyValue sourceLabel summaryLabel reportTable activeSess availHist
        initSz initW initH rowAde rowFilter1 rowFilter2 rowSummary rowActions
        mainLayout)
    csv = strcat(outDir "/mos_regions.csv")
    VBRMOSRegionPopupOutDir = outDir
    unless(isFile(csv)
      warn("VBR MOS report: CSV not found: %s\n" csv)
      return(nil)
    )
    rows = VBRMOSRegionReportReadRows(csv)
    choices = rows
    /* IC617 native sortable headers.  Clicking a header performs the sort
     * and draws the direction marker in the header automatically. */
    headers = list(list("Status" 52 'left 'string t nil nil)
                   list("Corner" 130 'left 'string t nil nil)
                   list("Hierarchy / device" 185 'left 'string t nil nil)
                   list("Model" 52 'left 'string t nil nil)
                   list("Region" 50 'right 'int t nil nil)
                   list("Ids" 85 'right 'scientific t nil nil)
                   list("Vgs" 72 'right 'scientific t nil nil)
                   list("Vds" 72 'right 'scientific t nil nil)
                   list("Vth" 72 'right 'scientific t nil nil)
                   list("Gm" 80 'right 'scientific t nil nil)
                   list("Gds" 80 'right 'scientific t nil nil)
                   list("Gm/Id" 68 'right 'scientific t nil nil))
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
    statusChoices = list("All" "FLAG" "OK")
    modelChoices = cons("All" VBRMOSRegionReportUniqueStrings(rows 3))
    regionChoices = cons("All" VBRMOSRegionReportUniqueStrings(rows 4))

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
    hierarchyField = hiCreateStringField(
      ?name 'VBRMOSRegionReportHierarchyField2
      ?prompt "Device"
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
    flagBtn = hiCreateButton(
      ?name 'VBRMOSRegionFlagButton2
      ?buttonText "Only FLAG (region != 2)"
      ?callback "VBRMOSRegionReportQuickFlag()")
    showAllBtn = hiCreateButton(
      ?name 'VBRMOSRegionShowAllButton2
      ?buttonText "Show All"
      ?callback "VBRMOSRegionReportResetFilters()")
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
     * labels, and the main report table dynamically resizes with the window. */
    if(and(isCallable('hiCreateLayoutForm)
           isCallable('hiCreateVerticalBoxLayout)
           isCallable('hiCreateHorizontalBoxLayout))
      progn(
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
            list(cornerField  'stretch 2)
            list(statusField  'stretch 1)
            list(modelField   'stretch 1)
            list(regionField  'stretch 1)))
        rowFilter2 = hiCreateHorizontalBoxLayout(
          'VBRMOSRegionRowFilter2_2
          ?spacing 6
          ?items list(
            list(hierarchyField 'stretch 3)
            list(applyBtn       'stretch 1)
            list(resetBtn       'stretch 1)
            list(flagBtn        'stretch 2)
            list(showAllBtn     'stretch 1)))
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
          ?spacing 6
          ?items list(
            list(rowAde      'stretch 0)
            list(rowFilter1  'stretch 0)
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
          ?minSize list(620 380)
          ?sizePolicy 'expanding)
      )
      progn(
        VBRMOSRegionReportForm = hiCreateAppForm(
          ?name 'VBRMOSRegionReportForm2
          ?fields list(
            list(historyField   10:8    290:28 82)
            list(loadAdeBtn     310:8   245:28)
            list(sourceLabel    565:10  685:24)
            list(cornerField    10:42   290:28 52)
            list(statusField    310:42  145:28 48)
            list(modelField     465:42  140:28 45)
            list(regionField    615:42  130:28 50)
            list(hierarchyField 755:42  285:28 52)
            list(applyBtn       1050:42  95:28)
            list(resetBtn       1155:42  95:28)
            list(flagBtn        10:76   175:26)
            list(showAllBtn     195:76   95:26)
            list(summaryLabel   305:78  945:24)
            list(reportTable    10:110 1240:566)
            list(openBtn        10:686  220:30)
            list(closeBtn       245:686  95:30)
            list(minBtn         355:686 100:30)
            list(maxBtn         470:686 100:30)
            list(restoreBtn     585:686 100:30))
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
  printf("\n=== Virtuoso MOS DC Region Report (UI Button Edition) ===\n")
  printf("  UI Entry 1: Click top toolbar 'MOS' button in Maestro / ADE XL / ADE L / Schematic\n")
  printf("  UI Entry 2: Right-click any History in ADE XL/Maestro Data View -> 'MOS DC Region Report'\n")
  printf("  UI Entry 3: Use 'ADE History' dropdown & 'Load ADE/Maestro History' button inside report window\n")
  printf("  CIW Entry : VBRMOSRegionReportOpen() / VBRMOSRegionReportFromADE() / VBRMOSRegionReport(dcop outDir)\n")
  printf("=========================================================\n")
  t
)

/* One-time load entry point: install on current schematics and keep the
 * background installer armed for schematics opened later. */
VBRMOSRegionReportInstallToolbar()



VBRMOSRegionReportHelp()
