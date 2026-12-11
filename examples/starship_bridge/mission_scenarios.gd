class_name MissionScenarios
extends RefCounted

static func get_scenarios() -> Dictionary:
	return {
		"tactical": {
			"title": "Tactical Shield & Reactor Override",
			"prompt": "Incoming solar flare in Kepler-442 — give me tactical shield and reactor override controls.",
			"program": """$shieldBoost = 82
$alertMode = false
ship = Query("get_ship_status", {}, {hull: 78, shields: 64, credits: 14200, sector: "Kepler-442"})
applyShields = Mutation("apply_shields", {boost: $shieldBoost, alert: $alertMode})
root = Stack([header, alertBanner, gauges, powerChart, controlCard, actionRow], "column", 10)
header = Card([CardHeader("Tactical Shield & Reactor Override", "Live OpenUI Lang 1.0 streamed directly into native Godot 4 Controls"), statusTags])
statusTags = Stack([Tag("SECTOR: " + ship.sector, "cyan"), Tag($alertMode ? "RED ALERT ACTIVE" : "CONDITION NOMINAL", $alertMode ? "red" : "green"), Tag("59/59 CONFORMANT", "violet")], "row", 8)
alertBanner = Callout($alertMode ? "RED ALERT — WEAPONS HOT" : "Solar Flare Approaching (ETA 42s)", $alertMode ? "All power routed to forward deflectors. Bridge blast shields engaged." : "Boost forward shield harmonics above 80% before coronal wave impact.", $alertMode ? "red" : "amber")
gauges = Card([Grid([RadialGauge("SHIELDS", $shieldBoost, 100, "cyan"), RadialGauge("HULL", ship.hull, 100, "emerald"), RadialGauge("REACTOR", 94, 100, "amber")], 3)], "Live Telemetry")
powerChart = Card([BarChart(["Shields", "Engines", "Weapons", "Sensors", "LifeSup"], [{name: "Allocated MW", data: [$shieldBoost, 68, $alertMode ? 95 : 42, 74, 88]}], "Reactor Power Distribution (MW)")])
controlCard = Card([Slider("shield_boost", "Forward Shield Harmonics (%)", 20, 100, $shieldBoost), CheckBox("red_alert", "Engage Bridge Red Alert Lighting", $alertMode)], "Live Reactive Controls ($state)")
actionRow = Buttons([Button("Commit Shield Boost", Action([@Run(applyShields), @ShipCommand("shield_flare", $shieldBoost)]), "primary"), Button($alertMode ? "Stand Down Alert" : "Trigger Red Alert", Action([@Set($alertMode, !$alertMode), @ShipCommand("toggle_alert", !$alertMode)]), $alertMode ? "success" : "danger"), Button("Reset Nominal", Action([@Reset($shieldBoost, $alertMode), @ShipCommand("reset_ship", 0)]), "secondary")], "row")
""",
		},
		"trade": {
			"title": "Galactic Trade & Cargo Manifest",
			"prompt": "Show our cargo manifest filtered by class, compute total value, and let me sell or buy fuel.",
			"program": """$category = "all"
manifest = Query("get_cargo_manifest", {}, {rows: [{item: "Helium-3 Cells", kind: "fuel", qty: 40, unitPrice: 120}, {item: "Quantum Relays", kind: "tech", qty: 12, unitPrice: 480}, {item: "Titanium Plates", kind: "hull", qty: 25, unitPrice: 190}, {item: "Cryo Medpacks", kind: "med", qty: 18, unitPrice: 210}]})
buyFuel = Mutation("buy_fuel", {units: 10})
sellTech = Mutation("sell_cargo", {item: "Quantum Relays"})
filtered = $category == "all" ? manifest.rows : @Filter(manifest.rows, "kind", "==", $category)
sortedRows = @Sort(filtered, "unitPrice", "desc")
root = Stack([header, kpis, filterBtns, manifestTable, tradeBtns], "column", 10)
header = Card([CardHeader("Galactic Trade & Cargo Manifest", "Client-side @Filter, @Sort, @Count, and @Sum computed natively in GDScript")])
kpis = Grid([Metric("Visible Lots", @Count(sortedRows), "filtered live", "cyan"), Metric("Total Units", @Sum(sortedRows.qty), "cargo bay", "emerald"), Metric("Peak Unit CR", @Max(sortedRows.unitPrice), "market high", "amber")], 3)
filterBtns = Buttons([Button("All Cargo", @Set($category, "all"), $category == "all" ? "primary" : "secondary"), Button("Fuel", @Set($category, "fuel"), $category == "fuel" ? "primary" : "secondary"), Button("Tech", @Set($category, "tech"), $category == "tech" ? "primary" : "secondary"), Button("Hull", @Set($category, "hull"), $category == "hull" ? "primary" : "secondary")], "row")
manifestTable = Card([Table([Col("Item", sortedRows.item), Col("Class", sortedRows.kind), Col("Qty", sortedRows.qty), Col("Unit CR", sortedRows.unitPrice)])], "Sorted Manifest (Descending Unit Price)")
tradeBtns = Buttons([Button("Buy +10 Helium-3 (-1,200 CR)", Action([@Run(buyFuel), @Run(manifest), @ShipCommand("trade_flash", 10)]), "primary"), Button("Sell Quantum Relays (+5,760 CR)", Action([@Run(sellTech), @Run(manifest), @ShipCommand("trade_flash", 5760)]), "success")], "row")
""",
		},
		"warp": {
			"title": "Warp Jump Plotter & Fuel Telemetry",
			"prompt": "Plot a hyperspace warp trajectory with fuel burn projection and jump authorization.",
			"program": """$destination = "proxima"
$navCode = "OMEGA-7"
$warpFactor = 7
engageWarp = Mutation("engage_warp", {destination: $destination, factor: $warpFactor, code: $navCode})
root = Stack([header, fuelChart, warpForm, jumpActions], "column", 10)
header = Card([CardHeader("Hyperspace Warp Jump Plotter", "Native Godot LineChart + Reactive Form bound to $destination and $warpFactor"), Stack([Tag("DRIVE READY", "green"), Tag("WARP FACTOR " + $warpFactor, "cyan")], "row", 8)])
fuelChart = Card([LineChart(["T+0s", "T+10s", "T+20s", "T+30s", "T+40s", "T+50s"], [{name: "Antimatter Output", data: [24, 48, 76, 92, 85, 62]}, {name: "Core Temp", data: [30, 38, 52, 64, 59, 44]}], "Projected Warp Envelope Telemetry")])
warpForm = Card([Form("warp_nav", [FormControl("Target Star System", Select("dest", [SelectItem("proxima", "Proxima Centauri (4.2 ly)"), SelectItem("trappist", "TRAPPIST-1e (39.5 ly)"), SelectItem("cygnus", "Cygnus X-1 Relay (61.0 ly)")], $destination)), FormControl("Navigation Authorization Code", Input("nav_code", "e.g. OMEGA-7", $navCode, {required: true, minLength: 4}), "Required for Class-IV hyperspace jump"), Slider("warp_factor", "Warp Factor Multiplier", 1, 9, $warpFactor)])], "Jump Parameters")
jumpActions = Buttons([Button("ENGAGE HYPERSPACE WARP", Action([@Run(engageWarp), @ShipCommand("engage_warp", $warpFactor)]), "primary"), Button("Abort & Drop Sublight", @ShipCommand("drop_warp", 0), "secondary")], "row")
""",
		},
		"diagnostics": {
			"title": "Crew Medical & Hull Diagnostics",
			"prompt": "Run full ship diagnostics across hull decks and dispatch repair drones.",
			"program": """ship = Query("get_ship_status", {}, {hull: 78, shields: 64, credits: 14200, sector: "Kepler-442"})
repairHull = Mutation("repair_hull", {amount: 18})
root = Stack([header, diagTabs, repairRow], "column", 10)
header = Card([CardHeader("Ship Hull & Crew Diagnostics", "Native Godot TabContainer with live Mutation healing hull integrity")])
diagTabs = Tabs([TabItem("hull", "Hull Decks", [Progress("Deck 1 — Bridge & Sensors", 96, 100, "emerald"), Progress("Deck 2 — Habitat Ring", 88, 100, "cyan"), Progress("Deck 3 — Forward Shield Array", ship.hull, 100, ship.hull < 80 ? "amber" : "emerald"), Progress("Deck 4 — Antimatter Core", 94, 100, "cyan")]), TabItem("crew", "Crew Vitals", [Grid([Metric("Active Crew", 42, "all stations", "emerald"), Metric("O2 Mix", "21.2%", "optimal", "cyan"), Metric("Medbay", 0, "no injuries", "green")], 3), List(["Cmdr. Vance — Bridge Watch (Nominal)", "Lt. Sato — Reactor Telemetry (Nominal)", "Dr. Okafor — Cryo Diagnostics (Standby)"])])])
repairRow = Buttons([Button("Dispatch Hull Repair Drones (+18%)", Action([@Run(repairHull), @Run(ship), @ShipCommand("repair_sparks", 18)]), "success"), Button("Ping Deep Space Beacon", @ToAssistant("Transmit status beacon to Starfleet Command", {hull: ship.hull}), "secondary")], "row")
""",
		},
	}
