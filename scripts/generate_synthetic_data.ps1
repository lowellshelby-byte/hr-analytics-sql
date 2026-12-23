<#
  generate_synthetic_data.ps1
  Builds the SYNTHETIC employee dataset (three CSVs in /data). All names,
  salaries, ratings and assignments are randomly generated and do not
  describe real people.

  Reproducible: the same -Seed always produces the same files.
  Usage:  powershell -ExecutionPolicy Bypass -File scripts\generate_synthetic_data.ps1
#>
param(
    [string]$OutDir    = (Join-Path $PSScriptRoot '..\data'),
    [int]$Seed         = 42,
    [int]$Employees    = 600,
    [int]$MgrsPerDept  = 4,
    [int]$ProjPerDept  = 12
)
$ErrorActionPreference = 'Stop'
$rng = New-Object System.Random($Seed)

function Pick($arr) { $arr[$rng.Next($arr.Count)] }
function WPick($items, $weights) {
    $total = ($weights | Measure-Object -Sum).Sum
    $r = $rng.NextDouble() * $total; $c = 0
    for ($i = 0; $i -lt $items.Count; $i++) { $c += $weights[$i]; if ($r -lt $c) { return $items[$i] } }
    return $items[$items.Count - 1]
}
function Q($v) { $s = [string]$v; if ($s -match '[ ,"]') { '"' + $s.Replace('"', '""') + '"' } else { $s } }
function Write-Csv($path, $rows) {
    $cols  = $rows[0].PSObject.Properties.Name
    $lines = @($cols -join ',') + @($rows | ForEach-Object { $r = $_; ($cols | ForEach-Object { Q $r.$_ }) -join ',' })
    [IO.File]::WriteAllLines($path, $lines, (New-Object Text.UTF8Encoding($false)))
}

# ---------- reference data ----------
$maleFirst   = 'James','Robert','Michael','William','David','Richard','Joseph','Thomas','Daniel','Matthew','Anthony','Mark','Steven','Paul','Andrew','Kevin','Brian','George','Edward','Ryan','Carlos','Wei','Raj','Hiro','Lucas'
$femaleFirst = 'Mary','Patricia','Jennifer','Linda','Elizabeth','Barbara','Susan','Jessica','Sarah','Karen','Nancy','Lisa','Margaret','Sandra','Ashley','Emily','Donna','Michelle','Carol','Amanda','Priya','Mei','Sofia','Yuki','Elena'
$lastNames   = 'Smith','Johnson','Williams','Brown','Jones','Garcia','Miller','Davis','Rodriguez','Martinez','Hernandez','Lopez','Gonzalez','Wilson','Anderson','Thomas','Taylor','Moore','Jackson','Martin','Lee','Perez','Thompson','White','Harris','Sanchez','Clark','Ramirez','Lewis','Robinson','Walker','Young','Allen','King','Wright','Scott','Torres','Nguyen','Hill','Flores','Patel','Sharma','Chen','Wang','Kim','Tanaka','Silva','Mueller','Dubois','Rossi'

$countries = @(
    @{N='USA';      C='NORTH AMERICA'; F=1.20; W=25},
    @{N='CANADA';   C='NORTH AMERICA'; F=1.05; W=10},
    @{N='COLOMBIA'; C='SOUTH AMERICA'; F=0.75; W=6},
    @{N='BRAZIL';   C='SOUTH AMERICA'; F=0.80; W=6},
    @{N='GERMANY';  C='EUROPE';        F=1.00; W=10},
    @{N='FRANCE';   C='EUROPE';        F=1.00; W=7},
    @{N='UK';       C='EUROPE';        F=1.05; W=8},
    @{N='INDIA';    C='ASIA';          F=0.70; W=15},
    @{N='CHINA';    C='ASIA';          F=0.85; W=7},
    @{N='JAPAN';    C='ASIA';          F=0.95; W=6}
)
$cw = @($countries | ForEach-Object { $_.W })

$depts = 'RETAIL','FINANCE','HEALTHCARE','AUTOMOTIVE'
$dw    = 30,25,25,20

$roles     = 'JUNIOR DATA SCIENTIST','ASSOCIATE DATA SCIENTIST','SENIOR DATA SCIENTIST','LEAD DATA SCIENTIST'
$roleBase  = 3000,4500,7000,9000
$expRange  = @(@(0,2),@(3,5),@(6,10),@(11,12))   # matches the Q11 title standard
$roleW     = 20,30,35,15
$mismatchRate = 0.06                              # share of staff whose title differs from the standard

$projNames = @{
 FINANCE    = 'Fraud Detection','Credit Risk Scoring','Loan Default Prediction','Algorithmic Trading Signals','Customer Churn Forecasting','Anti-Money Laundering Alerts','Invoice Anomaly Detection','Portfolio Optimization','Insurance Claims Triage','Payment Failure Prediction','Budget Forecasting','Credit Card Segmentation'
 HEALTHCARE = 'Drug Discovery','Early Detection of Lung Cancer','Patient Readmission Risk','Medical Image Segmentation','Clinical Trial Matching','Hospital Bed Forecasting','Sepsis Early Warning','Genomic Variant Ranking','Appointment No-Show Prediction','Medication Adherence Insights','EHR Text Mining','Wearable Vitals Monitoring'
 AUTOMOTIVE = 'Supply Chain Management','Predictive Maintenance','Autonomous Lane Detection','Warranty Claim Analytics','Dealer Demand Forecasting','Battery Degradation Modeling','Driver Behavior Scoring','Parts Inventory Optimization','EV Charging Demand','Assembly Line Defect Detection','Fuel Efficiency Modeling','Recall Risk Prediction'
 RETAIL     = 'Market Basket Analysis','Customer Sentiment Analysis','Demand Forecasting','Price Optimization','Recommendation Engine','Store Footfall Analytics','Promotion Uplift Modeling','Customer Lifetime Value','Returns Fraud Detection','Shelf Availability Monitoring','Loyalty Segmentation','Markdown Optimization'
}

# ---------- projects ----------
$projects = New-Object System.Collections.Generic.List[object]
$projByDept = @{}
$pn = 101
foreach ($d in $depts) {
    $projByDept[$d] = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $ProjPerDept; $i++) {
        $projId = "P$pn"; $pn++
        $start = (Get-Date '2022-01-01').AddDays($rng.Next(0, 912))
        $end   = $start.AddDays(60 + $rng.Next(0, 181))
        $status = WPick @('DONE','WIP','DELAYED','YTS') @(50,25,12,13)
        $projects.Add([pscustomobject][ordered]@{
            PROJECT_ID   = $projId
            PROJ_NAME    = $projNames[$d][$i]
            DOMAIN       = $d
            START_DATE   = $start.ToString('yyyy-MM-dd')
            CLOSURE_DATE = $end.ToString('yyyy-MM-dd')
            DEV_QTR      = 'Q' + [math]::Ceiling($start.Month / 3)
            STATUS       = $status
        })
        $projByDept[$d].Add($projId)
    }
}

# ---------- employees ----------
$emps = New-Object System.Collections.Generic.List[object]
$n = 1
function NewId { $script:n++; 'E{0:D4}' -f ($script:n - 1) }
function NewPerson {
    $g = WPick @('M','F') @(50,50)
    $first = if ($g -eq 'M') { Pick $maleFirst } else { Pick $femaleFirst }
    @{ G = $g; First = $first; Last = Pick $lastNames }
}
function Salary($base, $country) { [int]([math]::Round($base * $country.F * (0.92 + 0.16 * $rng.NextDouble()) / 100) * 100) }
function Rating { WPick @(1,2,3,4,5) @(8,17,35,25,15) }

# President
$pres = NewPerson
$presId = NewId
$emps.Add([pscustomobject][ordered]@{
    EMP_ID=$presId; FIRST_NAME='Margaret'; LAST_NAME='Cole'; GENDER='F'; ROLE='PRESIDENT'; DEPT='ALL'; EXP=22
    COUNTRY='USA'; CONTINENT='NORTH AMERICA'; SALARY=18000; EMP_RATING=5; MANAGER_ID='NULL'; PROJ_ID='NULL' })

# Managers (report to the President)
$mgrsByDept = @{}
foreach ($d in $depts) {
    $mgrsByDept[$d] = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $MgrsPerDept; $i++) {
        $p = NewPerson; $c = WPick $countries $cw; $id = NewId
        $emps.Add([pscustomobject][ordered]@{
            EMP_ID=$id; FIRST_NAME=$p.First; LAST_NAME=$p.Last; GENDER=$p.G; ROLE='MANAGER'; DEPT=$d
            EXP=$rng.Next(12,17); COUNTRY=$c.N; CONTINENT=$c.C; SALARY=(Salary 10500 $c); EMP_RATING=(Rating)
            MANAGER_ID=$presId; PROJ_ID='NULL' })
        $mgrsByDept[$d].Add($id)
    }
}

# Data scientists
$dsCount = $Employees - 1 - ($MgrsPerDept * $depts.Count)
for ($k = 0; $k -lt $dsCount; $k++) {
    $p = NewPerson; $c = WPick $countries $cw; $d = WPick $depts $dw; $id = NewId
    $tier = WPick @(0,1,2,3) $roleW
    $exp  = $rng.Next($expRange[$tier][0], $expRange[$tier][1] + 1)
    $roleIdx = $tier
    if ($rng.NextDouble() -lt $mismatchRate) {
        $roleIdx = $tier + $(if ($rng.Next(2) -eq 0) { 1 } else { -1 })
        if ($roleIdx -lt 0) { $roleIdx = 1 } elseif ($roleIdx -gt 3) { $roleIdx = 2 }
    }
    $proj = if ($rng.NextDouble() -lt 0.85) { Pick $projByDept[$d] } else { 'NULL' }
    $emps.Add([pscustomobject][ordered]@{
        EMP_ID=$id; FIRST_NAME=$p.First; LAST_NAME=$p.Last; GENDER=$p.G; ROLE=$roles[$roleIdx]; DEPT=$d
        EXP=$exp; COUNTRY=$c.N; CONTINENT=$c.C; SALARY=(Salary $roleBase[$roleIdx] $c); EMP_RATING=(Rating)
        MANAGER_ID=(Pick $mgrsByDept[$d]); PROJ_ID=$proj })
}

# ---------- write ----------
New-Item -ItemType Directory -Force $OutDir | Out-Null
Write-Csv (Join-Path $OutDir 'emp_record_table.csv') $emps
$dsCols = 'EMP_ID','FIRST_NAME','LAST_NAME','GENDER','ROLE','DEPT','EXP','COUNTRY','CONTINENT'
$ds = $emps | Where-Object { $_.ROLE -like '*DATA SCIENTIST' } | Select-Object $dsCols
Write-Csv (Join-Path $OutDir 'data_science_team.csv') @($ds)
Write-Csv (Join-Path $OutDir 'proj_table.csv') $projects
"Wrote {0} employees, {1} data scientists, {2} projects to {3}" -f $emps.Count, @($ds).Count, $projects.Count, (Resolve-Path $OutDir)
