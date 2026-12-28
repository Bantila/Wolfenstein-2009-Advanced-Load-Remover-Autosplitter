state("wolf2")
{
    // Addresses are resolved once when the game is attached.
}

startup
{
    vars.correct = null;
    vars.blocked = false;
    vars.worker = null;
    vars.ownerKey = null;
    vars.release = (Action)(() =>
    {
        if (vars.worker != null)
        {
            vars.stop.Set();
            vars.worker.Join(250);
            vars.worker = null;
        }
        string key = vars.ownerKey;
        lock (String.Intern("Wolf2009.ASL.owner"))
            if (key != null && Object.ReferenceEquals(AppDomain.CurrentDomain.GetData(key),vars.token))
                AppDomain.CurrentDomain.SetData(key,null);
    });
    vars.pause = false;
    vars.campaignSeen = false;
    vars.recoveryRun = null;
    vars.recoverySample = false;
    settings.Add("crashProtection", true, "Crash protection");
    settings.SetToolTip("crashProtection", "After Wolf2 exits during a run, keep Game Time paused through the menu and loading until gameplay resumes.");
    settings.Add("splits", true, "Enable splits");
    settings.SetToolTip("splits", "Enable automatic splits during the run. Load removal works independently.");
    settings.Add("missionsOnly", false, "Split on missions only", "splits");
    settings.SetToolTip("missionsOnly", "Check the ends to split at. Uncheck Farm, Castle and Airfield West to combine all three pairs. Keep Hans for the finish.");
    // Match labels to the map arrays below. Each switch belongs to the outgoing map.
    string[] mainNames = { "Train Station", "Dig Site", "Church", "Farm", "Caverns", "Hospital", "Cannery",
        "Castle", "Castle Top", "Airfield West", "Airfield East", "Zeppelin", "Hans" };
    string[] sideNames = { "Warehouse", "SS Headquarters", "Officer's House", "SS Paranormal Base", "Radio Tower" };
    Func<string,string> endKey = name => "end" + name.Replace(" ", "").Replace("'", "");
    foreach (string name in mainNames) settings.Add(endKey(name), true, name, "missionsOnly");
    settings.Add("sideMissions", false, "Include side missions", "missionsOnly");
    foreach (string name in sideNames)
        settings.Add(endKey(name), true, name, "sideMissions");

    settings.Add("mapSplit", true, "Split on every map change", "splits");
    settings.SetToolTip("mapSplit", "Map splits apply outside missions-only and collectibles-only modes.");
    settings.Add("splitHubs", true, "Split when leaving a hub", "mapSplit");
    settings.SetToolTip("splitHubs", "Splits when you travel from a hub to a mission.");
    settings.Add("midMapSplit", true, "Split between level sections", "mapSplit");
    settings.SetToolTip("midMapSplit", "Splits when moving between sections of one level, such as Castle to Castle Top.");
    settings.Add("collectibles", false, "Split on collectibles only", "splits");
    settings.SetToolTip("collectibles", "Split once per new Gold, Intel or Tome pickup. Ignore mission, hub and map splits.");
    settings.Add("counter", false, "Counters");
    // Remember completed sections until reset, including across process reconnects.
    vars.finished = new System.Collections.Generic.HashSet<string>();
    vars.storyMaps = new [] {
        "/game/trainyard/trainyard.mpk", "/game/digsite/digsite.mpk", "/game/church/church.mpk",
        "/game/farm/farm.mpk", "/game/farm/caverns.mpk", "/game/hospital/hospital.mpk",
        "/game/cannery/cannery.mpk", "/game/castle/castle.mpk", "/game/castle/castle_top.mpk",
        "/game/airfield/airfield_west.mpk", "/game/airfield/airfield_east.mpk",
        "/game/zeppelin/zeppelin.mpk", "/game/blacksun/blacksun.mpk"
    };
    vars.sideMaps = new [] {
        "/game/mtw/mtw_ware.mpk", "/game/mte/mte_ss_hq.mpk", "/game/mtw/mtw_off.mpk",
        "/game/mte/mte_para_hq.mpk", "/game/downtown/downtown_radio.mpk"
    };
    vars.endKeys = ((string[])vars.storyMaps).Concat((string[])vars.sideMaps)
        .Zip(mainNames.Concat(sideNames), (map, name) => new { map, name }).ToDictionary(x => x.map, x => endKey(x.name));
    vars.high = new int[3];
    vars.queued = 0;
    vars.valid = false;
    settings.Add("showCollectibles", false, "Show collectible counters", "counter");
    settings.SetToolTip("showCollectibles", "Show Gold, Intel and Tomes below the timer. Works with either split mode.");

    settings.Add("cords", false, "Show X, Y and Z coordinates", "counter");
    settings.SetToolTip("cords", "Show live player coordinates independently of collectible counters and automatic splits.");

    // Both panels use the same row ownership rules. Only touch rows bearing the
    // expected labels, colours and value format. Preserve unrelated Text components.
    vars.bindPanel = (Func<bool,bool,object[]>)((xyz,visible) =>
    {
        var rows = timer.Layout.LayoutComponents;
        string[] labels = xyz ? new [] { "X", "Y", "Z" } : new [] { "Gold", "Intel", "Tomes" };
        string[] suffix = xyz ? new [] { "", "", "" } : new [] { " / 260", " / 100", " / 23" };
        int[] colors = xyz ? new [] { 0xFF9696, 0xA2DBA8, 0x98CEFF } : new [] { 0xFFD27D, 0x98CEFF, 0xB4DBAB };
        object[] fields = new object[3];
        var all = rows.ToArray();
        // Older versions saved three unstyled numeric rows. Only migrate a
        // complete consecutive X/Y/Z set, including comma-decimal layouts.
        int legacy = -1, count = 0;
        if (xyz)
        {
            for (int k = 0; k < all.Length; k++)
            {
                var c = all[k].Component;
                if (c == null || c.GetType().Name != "TextComponent") { count = 0; continue; }
                dynamic t = c.GetType().GetProperty("Settings").GetValue(c, null);
                float value;
                if ((string)t.Text1 == "X") count = 0;
                if (!t.OverrideTextColor && !t.OverrideTimeColor && (string)t.Text1 == labels[count]
                    && float.TryParse(((string)t.Text2 ?? "").Replace(',', '.'), System.Globalization.NumberStyles.Float,
                        System.Globalization.CultureInfo.InvariantCulture, out value))
                {
                    if (++count == 3) { legacy = k - 2; break; }
                }
                else count = 0;
            }
        }
        for (int k = 0; k < all.Length; k++)
        {
            var comp = all[k].Component;
            if (comp == null || comp.GetType().Name != "TextComponent") continue;
            dynamic text = comp.GetType().GetProperty("Settings").GetValue(comp, null);
            int n = Array.IndexOf(labels, (string)text.Text1);
            if (n < 0) continue;
            bool oldRow = legacy >= 0 && k == legacy + n;
            if (!oldRow && (!text.OverrideTextColor || !text.OverrideTimeColor
                || (text.TextColor.ToArgb() & 0xffffff) != colors[n]
                || (text.TimeColor.ToArgb() & 0xffffff) != colors[n]
                || !((string)text.Text2 ?? "").EndsWith(suffix[n], StringComparison.Ordinal))) continue;
            if (!visible || fields[n] != null)
            {
                rows.Remove(all[k]);
                comp.Dispose();
                continue;
            }
            fields[n] = text;
        }
        for (int n = 0; visible && n < labels.Length; n++)
        {
            if (fields[n] == null)
            {
                var assembly = Assembly.LoadFrom(@"Components\LiveSplit.Text.dll");
                var comp = (LiveSplit.UI.Components.IComponent)Activator.CreateInstance(
                    assembly.GetType("LiveSplit.UI.Components.TextComponent"), timer);
                fields[n] = comp.GetType().GetProperty("Settings").GetValue(comp, null);
                rows.Add(new LiveSplit.UI.Components.LayoutComponent("LiveSplit.Text.dll", comp));
            }
            dynamic field = fields[n];
            field.Text1 = labels[n];
            field.Text2 = "--" + suffix[n];
            field.OverrideTextColor = true;
            field.OverrideTimeColor = true;
            field.TextColor = System.Drawing.Color.FromArgb(colors[n] | unchecked((int)0xff000000));
            field.TimeColor = field.TextColor;
        }
        return fields;
    });

    // Game Time prompt adapted from Dude Simulator 3.
    if (timer.CurrentTimingMethod == TimingMethod.RealTime)
        {
        var timingMessage = MessageBox.Show (
               "This game uses Time without Loads (Game Time) as the main timing method.\n"+
                "LiveSplit is currently set to show Real Time (RTA).\n"+
                "Would you like to set the timing method to Game Time? This will make verification easier",
                "LiveSplit | Wolfenstein",
               MessageBoxButtons.YesNo,MessageBoxIcon.Question
            );

            if (timingMessage == DialogResult.Yes)
            {
                timer.CurrentTimingMethod = TimingMethod.GameTime;
            }
        }

}

update
{
    // LiveSplit may keep the same layout when a different splits file opens.
    // Reset pickup tracking on run replacement. Renaming a run is harmless.
    if (!Object.ReferenceEquals(vars.activeRun, timer.Run))
    {
        vars.activeRun = timer.Run;
        vars.recoveryRun = null;
        vars.clockValid = false;
        vars.lastSample = null;
        vars.finished.Clear();
        vars.valid = false;
        vars.queued = 0;
        vars.high = new int[3];
        vars.display = -1;
        vars.transition.Reset();
        vars.pause = false;
    }
    if (timer.Run == null) return false;

    // An automatic splitter and a layout can both load this script. Only
    // one instance may drive a particular LiveSplit state.
    long stamp = ((System.Diagnostics.Stopwatch)vars.clock).Elapsed.Ticks;
    bool changed = false, backlog = false;
    vars.correct = null;
    vars.advance = false;
    if (game != null)
    {
        string key = vars.ownerKey;
        var domain = AppDomain.CurrentDomain;
        lock (String.Intern("Wolf2009.ASL.owner"))
        {
            object owner = domain.GetData(key);
            vars.blocked = owner != null && !Object.ReferenceEquals(owner,vars.token);
            if (vars.blocked) return false;
            if (owner == null) domain.SetData(key,vars.token);
        }
        if (vars.worker == null || !vars.worker.IsAlive)
        {
            if (stamp < vars.retry) return false;
            vars.retry = stamp + TimeSpan.TicksPerSecond*3;
            try { vars.attach(); }
            catch (Exception ex)
            {
                vars.trace("Attach failed: " + ex.Message);
                print("Wolf2009: " + ex.Message);
                domain.SetData(key,null);
                return false;
            }
            vars.lastSample = null;
            vars.clockValid = false;
        }
        var queue = (System.Collections.Generic.Queue<Tuple<long,string,bool,bool,bool,string>>)vars.events;
        Tuple<long,string,bool,bool,bool,string> prior = vars.lastSample, sample = prior;
        lock(queue)
        {
            if (queue.Count > 0)
            {
                sample = queue.Dequeue();
                if (prior==null || (timer.CurrentPhase != TimerPhase.Running && timer.CurrentPhase != TimerPhase.Paused))
                    while(queue.Count>0) sample = queue.Dequeue();
                stamp = sample.Item1;
                changed = true;
                backlog = queue.Count>0;
            }
        }
        if (sample==null) return false;
        if (prior==null) { prior=sample; vars.campaignSeen=sample.Item4 && timer.CurrentPhase!=TimerPhase.NotRunning; }
        vars.lastSample=sample;
        old.map=prior.Item2; old.loading=prior.Item3; old.playingMovie=prior.Item4; old.missionComplete=prior.Item5;
        current.map=sample.Item2; current.loading=sample.Item3; current.playingMovie=sample.Item4;
        current.missionComplete=sample.Item5; current.videoPath=sample.Item6;
    }

    // Track transitions even before a manual timer start. isLoading only runs
    // once the timer is active. Read the map before updating optional UI text.
    var tick = (System.Diagnostics.Stopwatch)vars.tick;
    long gap = tick.ElapsedMilliseconds;
    tick.Restart();
    // The dossier can close before the map changes, and the map name can
    // change before gamex86 sets its loading flag. Keep one continuous pause.
    var pending = (System.Diagnostics.Stopwatch)vars.transition;
    string map = current.map;
    string previous = old.map;
    bool mapChanged = !String.IsNullOrEmpty(previous) && !String.IsNullOrEmpty(map)
        && previous != map && map != vars.menuName;
    string video = current.videoPath ?? "";
    bool travelMovie = current.playingMovie
        && video.IndexOf("trans_", StringComparison.OrdinalIgnoreCase) >= 0
        && video.EndsWith(".bik", StringComparison.OrdinalIgnoreCase);

    if (current.loading || old.loading || map == vars.menuName)
        pending.Reset(); // the normal loading flag takes over, no delay after it clears
    else if (current.missionComplete || mapChanged || travelMovie)
        pending.Restart();
    else if (pending.IsRunning && current.playingMovie)
        pending.Restart();
    else if (pending.IsRunning && pending.ElapsedMilliseconds >= 3000)
        pending.Reset(); // cancelled transition or missed load; never freeze indefinitely

    bool pause = current.loading || current.playingMovie || current.missionComplete || pending.IsRunning;
    // A reattached process can spend a long time in menus. Keep the saved
    // attempt frozen until we see a playable map, a player and no load or movie.
    bool recovering = vars.recoveryRun != null && Object.ReferenceEquals(vars.recoveryRun, timer.Run)
        && settings["crashProtection"] && (timer.CurrentPhase == TimerPhase.Running || timer.CurrentPhase == TimerPhase.Paused);
    vars.recoverySample = recovering;
    if (recovering)
    {
        bool ready = !pause && !String.IsNullOrEmpty(map) && map != vars.menuName
            && map != "/game/empty/empty.mpk" && map.StartsWith("/game/", StringComparison.OrdinalIgnoreCase)
            && map.EndsWith(".mpk", StringComparison.OrdinalIgnoreCase);
        int player;
        if (ready && game != null && (IntPtr)vars.playerSlot != IntPtr.Zero)
            ready = game.ReadValue<int>((IntPtr)vars.playerSlot, out player) && player != 0;
        if (ready) vars.recoveryRun = null;
        else pause = true;
    }
    else vars.recoveryRun = null;
    bool edge = pause != vars.pause || map != previous || current.loading != old.loading
        || current.playingMovie != old.playingMovie || current.missionComplete != old.missionComplete;
    if (game != null)
    {
        // Game Time normally advances in LiveSplit. At an edge, reconcile it
        // against the original observation time, even after a missed UI tick.
        var clock = (System.Diagnostics.Stopwatch)vars.clock;
        long now = clock.Elapsed.Ticks;
        if (timer.CurrentPhase != TimerPhase.Running)
            vars.clockValid = false;
        else if (!vars.clockValid)
        {
            vars.anchorTicks = now;
            vars.anchorGame = (timer.CurrentTime.GameTime ?? timer.CurrentTime.RealTime ?? timer.Run.Offset).Ticks;
            vars.clockValid = true;
        }
        else if (changed || pause != vars.pause)
        {
            long origin = vars.anchorTicks;
            long at = Math.Max(origin, changed ? stamp : now);
            long gt = (long)vars.anchorGame + (vars.pause ? 0L : at-origin);
            vars.anchorTicks = at;
            vars.anchorGame = gt;
            vars.correct = TimeSpan.FromTicks(gt);
            vars.advance = !pause && !backlog;
        }
    }
    vars.pause = pause;
    if (vars.log && (edge || gap >= 500 || timer.CurrentPhase != vars.phase))
    {
        vars.phase = timer.CurrentPhase;
        vars.trace(map + " load=" + current.loading + " movie=" + current.playingMovie
            + " results=" + current.missionComplete + " pause=" + pause + " gapMs=" + gap
            + " deliveryMs=" + (changed ? (((System.Diagnostics.Stopwatch)vars.clock).Elapsed.Ticks-stamp)/10000L : 0L)
            + " phase=" + timer.CurrentPhase + " pausedBefore=" + timer.IsGameTimePaused
            + " GT=" + timer.CurrentTime.GameTime + " RT=" + timer.CurrentTime.RealTime);
    }
    bool campaign = current.playingMovie && System.Text.RegularExpressions.Regex.IsMatch(video,
        @"(?i)(?:^|[\\/])wolf_campaign_start_vo_[a-z0-9]+(?:[_-][a-z0-9]+)*\.bik\z");
    vars.resetCampaign = campaign && !vars.campaignSeen;
    vars.campaignSeen = current.playingMovie && (campaign || vars.campaignSeen);
    bool items = settings["collectibles"];
    if (items != vars.itemMode)
    {
        vars.valid = false;
        vars.queued = 0;
        vars.high = new int[3];
        vars.itemMode = items;
    }
    vars.intro = !vars.campaignSeen && map == "/game/trainyard/trainyard.mpk" && current.playingMovie && (!items || !travelMovie);
    // Bind once per layout or toggle. Moving the player only changes text,
    // so no layout scan or component creation is needed on normal frames.
    bool show = settings["showCollectibles"];
    bool xyz = settings["cords"];
    if (game != null && xyz && !pause)
    {
        IntPtr pos = vars.pos;
        current.X_cord = game.ReadValue<float>(pos);
        current.Y_cord = game.ReadValue<float>(pos+4);
        current.Z_cord = game.ReadValue<float>(pos+8);
    }
    if (!Object.ReferenceEquals(vars.itemPanel, timer.Layout))
    {
        vars.itemPanel = timer.Layout;
        vars.display = -1;
        vars.xyzState = -1;
        vars.itemRows = null;
        vars.xyzRows = null;
    }
    if (timer.Layout != null)
    {
        try
        {
            if (vars.xyzState != (xyz ? 1 : 0))
            {
                vars.xyzRows = vars.bindPanel(true,xyz);
                vars.xyzState = xyz ? 1 : 0;
            }
            if (xyz && !pause && !old.loading && map != vars.menuName && !String.IsNullOrEmpty(map))
            {
                dynamic[] fields = vars.xyzRows;
                for (int n = 0; n < 3; n++)
                {
                    float v = n == 0 ? current.X_cord : (n == 1 ? current.Y_cord : current.Z_cord);
                    if (float.IsNaN(v) || float.IsInfinity(v)) continue;
                    string value = v.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture);
                    if (fields[n].Text2 != value) fields[n].Text2 = value;
                }
            }
        }
        catch (Exception ex) { print("Coordinate display: " + ex.Message); }
        try
        {
            if ((show && vars.itemRows == null) || (!show && vars.display != -2))
            {
                object[] fields = vars.bindPanel(false,show);
                vars.itemRows = show ? fields : null;
                vars.display = show ? -1 : -2;
            }
        }
        catch (Exception ex) { print("Collectible display: " + ex.Message); }
    }
    if (!items && !show) return;
    if (game != null)
    {
        IntPtr basePtr = vars.itemsBase;
        current.gold = game.ReadValue<int>(basePtr);
        current.goldMax = game.ReadValue<int>(basePtr+4);
        current.intel = game.ReadValue<int>(basePtr+0x1300);
        current.intelMax = game.ReadValue<int>(basePtr+0x1304);
        current.tomes = game.ReadValue<int>(basePtr+0x2600);
        current.tomesMax = game.ReadValue<int>(basePtr+0x2604);
    }
    bool menu = map == vars.menuName;
    int g = current.gold, i = current.intel, t = current.tomes;
    // Ignore incomplete reads during initialization and save restoration.
    // Use the next valid sample as a baseline without splitting.
    if (current.goldMax != 260 || current.intelMax != 100 || current.tomesMax != 23 ||
        g < 0 || g > 260 || i < 0 || i > 100 || t < 0 || t > 23)
    {
        vars.valid = false;
        return;
    }

    int[] high = vars.high;
    bool idle = timer.CurrentPhase == TimerPhase.NotRunning;
    bool playing = timer.CurrentPhase == TimerPhase.Running && !pause
        && !menu && !String.IsNullOrEmpty(map) && !old.loading && map == previous;
    // A manual start in the menu can precede New Game clearing a prior save.
    bool freshCampaign = menu && current.playingMovie && g == 0 && i == 0 && t == 0
        && timer.CurrentSplitIndex == 0;
    if (idle || freshCampaign)
    {
        high[0] = g; high[1] = i; high[2] = t;
        vars.queued = 0;
    }
    else
    {
        // Rebase saves and transitions silently. Keep the high-water mark on
        // rollback, so recovering lost progress cannot advance the run twice.
        if (items && playing && !vars.recoverySample && vars.valid && settings.SplitEnabled)
            vars.queued += Math.Max(0,g-high[0]) + Math.Max(0,i-high[1]) + Math.Max(0,t-high[2]);
        high[0] = Math.Max(g, high[0]);
        high[1] = Math.Max(i, high[1]);
        high[2] = Math.Max(t, high[2]);
    }
    vars.valid = true;

    // Each possible count triple has a unique key: 101 Intel states (0..100)
    // and 24 Tome states (0..23). Only touch the UI when the key changes.
    int display = (g * 101 + i) * 24 + t;
    if (show && display != vars.display && !current.loading && timer.Layout != null)
    {
        try
        {
            dynamic[] fields = vars.itemRows;
            if (fields == null) return;
            fields[0].Text2 = g + " / 260";
            fields[1].Text2 = i + " / 100";
            fields[2].Text2 = t + " / 23";
            vars.display = display;
        }
        catch (Exception ex) { print("Collectibles display: " + ex.Message); }
    }
}

init
{
    vars.release();
    // Preserve the per-attempt state on a game restart, but not a run change.
    bool sameAttempt = Object.ReferenceEquals(vars.recoveryRun, timer.Run) && timer.Run != null;
    if (!sameAttempt) vars.recoveryRun = null;
    vars.playerSlot = IntPtr.Zero;
    vars.activeRun = timer.Run;
    vars.valid = false;
    vars.queued = 0;
    vars.display = -1;
    if (!sameAttempt) vars.itemMode = false;
    vars.itemPanel = null;
    vars.xyzState = -1;
    vars.xyzRows = null;
    vars.itemRows = null;
    vars.transition = new System.Diagnostics.Stopwatch();
    // Opt-in verification. Only write to the existing local test log.
    vars.trace = (Action<string>)(line => {
        string entry = DateTime.Now.ToString("HH:mm:ss.fff ") + line + Environment.NewLine;
        System.Threading.ThreadPool.QueueUserWorkItem(ignored => {
            try {
                const string path = @"D:\Wolf2009AutoSplitter\live.log";
                lock (String.Intern("Wolf2009.ASL.log"))
                    if (System.IO.File.Exists(path)) System.IO.File.AppendAllText(path,entry);
            } catch (System.Exception) { /* logging must not interrupt timing */ }
        });
    });
    if (game != null) vars.trace("init " + System.Diagnostics.Process.GetCurrentProcess().ProcessName + " game=" + game.Id);
    vars.pause = sameAttempt;
    vars.tick = System.Diagnostics.Stopwatch.StartNew();
    vars.phase = timer.CurrentPhase;
    vars.log = game != null && System.IO.File.Exists(@"D:\Wolf2009AutoSplitter\live.log");
    vars.worker = null;
    vars.clock = System.Diagnostics.Stopwatch.StartNew();
    vars.lastSample = null;
    vars.clockValid = false;
    vars.correct = null;
    vars.blocked = false;
    vars.ownerKey = "Wolf2009.ASL." + System.Runtime.CompilerServices.RuntimeHelpers.GetHashCode(timer);
    vars.token = new object();
    vars.retry = 0L;
    vars.attach = (Action)(() =>
    {
        // Scan the executable code sections once per attachment. Resolve the
        // absolute operands in the running process, including DLL relocations.
        var images = game.ModulesWow64Safe();
        Func<string,string,SignatureScanner> code = (name, section) =>
        {
            var module = images.First(m => String.Equals(m.ModuleName,name,StringComparison.OrdinalIgnoreCase));
            IntPtr start = module.BaseAddress;
            int pe = game.ReadValue<int>(start+60);
            if (pe <= 0 || pe > 65536 || game.ReadValue<int>(start+pe) != 0x4550)
                throw new Exception("Invalid PE header: " + name);
            int count = game.ReadValue<ushort>(start+pe+6);
            IntPtr table = start+pe+24+game.ReadValue<ushort>(start+pe+20);
            for (int j=0; j<count && j<96; j++)
            {
                IntPtr p = table+j*40;
                if (game.ReadString(p,ReadStringType.ASCII,8) != section) continue;
                int size = game.ReadValue<int>(p+8), rva = game.ReadValue<int>(p+12);
                if (size>0 && rva>0 && size<=module.ModuleMemorySize-rva)
                    return new SignatureScanner(game,start+rva,size);
            }
            throw new Exception("Missing code section: " + name);
        };
        // Wolf2 is a 32-bit process. Enhanced Engine can allocate objects
        // above 2 GiB. Preserve all 32 address bits in both LiveSplit hosts.
        Func<int,IntPtr> pointer32 = raw => IntPtr.Size == 4
            ? new IntPtr(raw) : new IntPtr((long)unchecked((uint)raw));
        Func<SignatureScanner,int,string,int,IntPtr> resolve = (scan,offset,pattern,field) =>
        {
            var hits = scan.ScanAll(new SigScanTarget(offset,pattern),1).Take(2).ToArray();
            if (hits.Length!=1) throw new Exception("Missing or ambiguous signature: " + pattern);
            IntPtr address = pointer32(game.ReadValue<int>(hits[0])) + field;
            var module = images.First(m => scan.Address.ToInt64()>=m.BaseAddress.ToInt64()
                && scan.Address.ToInt64()<m.BaseAddress.ToInt64()+m.ModuleMemorySize);
            long delta = address.ToInt64()-module.BaseAddress.ToInt64();
            if (delta<=0 || delta>=module.ModuleMemorySize) throw new Exception("Invalid operand: " + pattern);
            return address;
        };
        var exe = code("Wolf2.exe",".text");
        var dll = code("Gamex86.dll",".text");
        var bik = code("binkw32.dll","BINK");
        IntPtr mapPtr = resolve(exe,6,"14 00 00 00 C7 05 ?? ?? ?? ?? ?? ?? ?? ?? 5B C3 CC CC",0);
        IntPtr path = resolve(exe,6,"68 00 04 00 00 68 ?? ?? ?? ?? 52 8B 54 24 14 52 8B 54 24 14 52 FF D0 C2 0C 00",28);
        IntPtr pos = resolve(exe,4,"F3 0F 11 05 ?? ?? ?? ?? F3 0F 11 0D ?? ?? ?? ?? F3 0F 11 15 ?? ?? ?? ?? 8B 01 8B 50 40",0);
        IntPtr load = resolve(dll,1,"B9 ?? ?? ?? ?? C7 44 24 30 00 00 00 00 E8 D4 1F F1 FF 68 ?? ?? ?? ?? E8 ?? ?? ?? ?? 83 C4 04", -44);
        IntPtr results = resolve(dll,4,"83 EC 30 A1 ?? ?? ?? ?? 53 56 33 DB 3B C3 8B F1 89 74 24 0C 74 0C",0);
        IntPtr items = resolve(dll,2,"80 3D ?? ?? ?? ?? 00 75 16 83 3D ?? ?? ?? ?? 00 75 0D A1 ?? ?? ?? ?? 83 C0 01 A3 ?? ?? ?? ?? C2 04 00",63);
        IntPtr movie = resolve(bik,6,"8D 34 C0 8D 34 B5 ?? ?? ?? ?? 85 F6 C7 04 85",32);
        // Check for a spawned player after reconnecting. A missing optional signature
        // must never disable the load remover or the regular splits.
        vars.playerSlot = IntPtr.Zero;
        try
        {
            vars.playerSlot = resolve(dll,6,"8B 57 08 83 3C 95 ?? ?? ?? ?? 00 74 27 8B 4C 24 10 83 C1 01 3B 4C 24 14",0);
        }
        catch (Exception ex) { print("Optional player lookup: " + ex.Message); }
        vars.pos = pos;
        vars.itemsBase = items;
        var loading = new MemoryWatcher<byte>(load);
        var playing = new MemoryWatcher<byte>(movie);
        var resultPtr = new MemoryWatcher<int>(results);
        var levelPtr = new MemoryWatcher<int>(mapPtr);
        // Keep process reads independent of LiveSplit's UI. Queue transitions,
        // not frames. Only the ASL thread is allowed to modify the timer.
        var queue = new System.Collections.Generic.Queue<Tuple<long,string,bool,bool,bool,string>>();
        var clock = (System.Diagnostics.Stopwatch)vars.clock;
        var stop = new System.Threading.ManualResetEventSlim(false);
        vars.stop = stop;
        vars.events = queue;
        // WinForms WM_TIMER messages can be starved by painting and input.
        // Post one UI callback when a timing edge arrives. Resolve only this
        // ASL instance. Never change the run or split from the reader thread.
        Form window = timer.Form;
        Action pulse = null;
        if (window!=null && window.IsHandleCreated && !window.IsDisposed)
        {
            var components = new System.Collections.Generic.List<LiveSplit.UI.Components.IComponent>();
            if (timer.Layout!=null) components.AddRange(timer.Layout.Components);
            if (timer.Run!=null && timer.Run.AutoSplitter!=null)
                components.Add(timer.Run.AutoSplitter.Component);
            foreach (var component in components)
            {
                if (component==null || component.GetType().Name!="ASLComponent") continue;
                var property = component.GetType().GetProperty("Script");
                if (property==null) continue;
                object script = property.GetValue(component,null);
                if (script==null || !Object.ReferenceEquals(script.GetType().GetProperty("Vars").GetValue(script,null),vars)) continue;
                var method = script.GetType().GetMethod("Update",new Type[] { typeof(LiveSplitState) });
                if (method!=null)
                    pulse = (Action)(() => method.Invoke(script,new object[] {timer}));
                break;
            }
        }
        int posted = 0;
        Action drain = () =>
        {
            try
            {
                // Bound catch-up work per callback and allow repainting.
                for (int i=0; i<8 && !stop.IsSet; i++)
                {
                    lock(queue) { if (queue.Count==0) break; }
                    pulse();
                }
            }
            catch (Exception ex) { vars.trace("UI notification: " + ex.GetBaseException().Message); }
            finally { System.Threading.Interlocked.Exchange(ref posted,0); }
        };
        Action notify = () =>
        {
            if (pulse!=null && !stop.IsSet && System.Threading.Interlocked.Exchange(ref posted,1)==0)
            {
                try { window.BeginInvoke(drain); }
                catch (InvalidOperationException) { System.Threading.Interlocked.Exchange(ref posted,0); }
            }
        };

        var thread = new System.Threading.Thread(() =>
        {
            Tuple<long,string,bool,bool,bool,string> last = null;
            try
            {
                while (!stop.IsSet)
                {
                    loading.Update(game);
                    playing.Update(game);
                    resultPtr.Update(game);
                    levelPtr.Update(game);
                    bool busy = loading.Current != 0, film = playing.Current != 0;
                    int ptr = resultPtr.Current;
                    byte done = 0;
                    if (ptr!=0 && !game.ReadValue<byte>(pointer32(ptr)+0x268,out done))
                        done = (byte)(last!=null && last.Item5 ? 1 : 0);
                    string level;
                    if (levelPtr.Current==0 || !game.ReadString(pointer32(levelPtr.Current)+4,ReadStringType.ASCII,128,out level)
                        || String.IsNullOrEmpty(level) || !level.EndsWith(".mpk",StringComparison.OrdinalIgnoreCase))
                        level = last==null ? "" : last.Item2;
                    string video = film ? game.ReadString(path,ReadStringType.ASCII,96) : "";
                    if (last==null || level!=last.Item2 || busy!=last.Item3 || film!=last.Item4
                        || (done!=0)!=last.Item5 || video!=last.Item6)
                    {
                        last = Tuple.Create(clock.Elapsed.Ticks,level,busy,film,done!=0,video);
                        lock(queue)
                        {
                            if (queue.Count>=512) queue.Dequeue();
                            queue.Enqueue(last);
                        }
                        notify();
                    }
                    stop.Wait(5);
                }
            }
            catch (Exception ex) { vars.trace("Watcher stopped: " + ex.Message); }
        });
        thread.IsBackground = true;
        thread.Name = "Wolf2009 timing";
        thread.Start();
        vars.worker = thread;
        vars.trace("Watcher attached: seven timing signatures, pid=" + game.Id + " notify=" + (pulse!=null));
    });
    vars.menuName = "/game/menu/menu.mpk";
    vars.tavernName = "/game/tavern/tavern.mpk";
    vars.zeppelinName = "/game/zeppelin/zeppelin.mpk";
    vars.blackSunName = "/game/blacksun/blacksun.mpk";
    vars.hubMaps = new [] {"/game/mtw/mtw.mpk", "/game/mte/mte.mpk", "/game/downtown/downtown.mpk", "/game/downtown/downtown_west.mpk"};
}

start
{
    return vars.intro;
}

split
{
    // Restoring a saved game is not a map split or a collectible pickup.
    if (vars.recoverySample) return false;
    // LiveSplit accepts one split per poll. Drain a multi-pickup burst over
    // successive polls and never fall through to the mission rules in this mode.
    if (settings["collectibles"])
    {
        if (timer.CurrentPhase != TimerPhase.Running || !settings.SplitEnabled || vars.queued <= 0)
            return false;
        vars.queued--;
        return true;
    }

    if (settings["missionsOnly"])
    {
        if (!settings["splits"] || timer.CurrentPhase != TimerPhase.Running) return false;
        string from = old.map, to = current.map;
        // Only these forward transitions mark a named section without a
        // guaranteed results screen. A travel destination alone is never enough.
        string[] story = vars.storyMaps;
        bool forward = (from == story[3] && to == story[4])     // Farm -> Caverns
            || (from == story[7] && to == story[8])             // Castle -> Castle Top
            || (from == story[9] && to == story[10])            // Airfield West -> East
            || (from == story[10] && to == story[11])           // Airfield East -> Zeppelin
            || (from == story[11] && to == story[12]);          // Zeppelin -> Black Sun
        bool result = from == to && current.missionComplete && !old.missionComplete;
        if (!forward && !result) return false;
        // Check the same endpoint for both results and forward transitions.
        var keys = (System.Collections.Generic.Dictionary<string,string>)vars.endKeys;
        string key;
        if (from == null || !keys.TryGetValue(from, out key) || !settings[key]) return false;
        // A result and the subsequent transition count only once.
        return vars.finished.Add(from);
    }

    // Black Sun ends the standard run even when intermediate splits are disabled.
    if (current.map == vars.blackSunName && current.missionComplete && !old.missionComplete)
        return true;

    if (!settings["splits"])
        return false;

    // Split once when the mission results screen opens.
    if (current.map == old.map)
        return current.missionComplete && !old.missionComplete;

    if (String.IsNullOrEmpty(old.map) || String.IsNullOrEmpty(current.map)) return false;

    // Ignore tavern transitions in both directions.
    if (current.map == vars.tavernName || old.map == vars.tavernName)
        return false;

    // Ignore transitions to and from the main menu.
    if (current.map == vars.menuName || old.map == vars.menuName)
        return false;

    // Zeppelin and Black Sun have no intervening hub.
    if (current.map == vars.zeppelinName || current.map == vars.blackSunName)
        return false;

    bool enteringHub = false;
    bool leavingHub = false;
    foreach (string hubMap in vars.hubMaps)
    {
        if (!enteringHub && current.map == hubMap)
            enteringHub = true;

        if (!leavingHub && old.map == hubMap)
            leavingHub = true;
    }

    if (settings["splitHubs"] && leavingHub)
        return true;

    if (settings["midMapSplit"] && !(enteringHub || leavingHub))
        return true;
}

onStart
{
    if (vars.blocked) return;
    vars.recoveryRun = null;
    vars.recoverySample = false;
    if (vars.worker != null)
    {
        vars.anchorTicks = ((System.Diagnostics.Stopwatch)vars.clock).Elapsed.Ticks;
        vars.anchorGame = timer.Run.Offset.Ticks;
        vars.clockValid = true;
    }
    vars.finished.Clear();
    vars.queued = 0;
    // A manual start may occur between the map switch and the next ASL tick.
    if (vars.pause && timer.CurrentPhase == TimerPhase.Running)
    {
        timer.IsGameTimeInitialized = true;
        timer.IsGameTimePaused = true;
        timer.GameTimePauseTime = timer.Run.Offset;
    }
}

onReset
{
    vars.recoveryRun = null;
    vars.recoverySample = false;
    vars.clockValid = false;
    vars.correct = null;
    vars.finished.Clear();
    // A new attempt can collect every item again.
    vars.queued = 0;
    vars.valid = false;
    vars.high = new int[3];
}

isLoading
{
    return vars.pause;
}

gameTime
{
    // Account for time spent in ASL and rendering after a resume event.
    if (vars.correct != null && vars.advance)
    {
        long now = ((System.Diagnostics.Stopwatch)vars.clock).Elapsed.Ticks;
        return TimeSpan.FromTicks((long)vars.anchorGame + Math.Max(0L,now-(long)vars.anchorTicks));
    }
    return vars.correct;
}

shutdown
{
    vars.release();
}

exit
{
    vars.release();
    if (vars.blocked) return;
    // Do not pause a replacement run if the game exits between updates.
    if (timer.Run != null && Object.ReferenceEquals(vars.activeRun, timer.Run)
        && (timer.CurrentPhase == TimerPhase.Running || timer.CurrentPhase == TimerPhase.Paused))
    {
        // Only a process exit arms recovery. Opening the menu normally does not.
        vars.recoveryRun = timer.Run;
        vars.clockValid = false;
        vars.correct = null;
        timer.IsGameTimePaused = true;
    }
}

reset
{
    // LiveSplit exposes this action as the independent Reset checkbox.
    // Only the first matching sample of a playing campaign intro can reset.
    return settings.ResetEnabled && vars.resetCampaign;
}
