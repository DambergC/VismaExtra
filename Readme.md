# VismaExtra

En samling skript:

- [`p-clients.ps1`](p-clients.ps1) skapar installationskommandon för Visma-klienterna PPP, PUD och PFH.
- [`FolderSettings.ps1`](FolderSettings.ps1) säkerhetskopierar och återställer NTFS-säkerhet för en lokal mapp och inställningar för SMB-delningar som pekar direkt på mappen.

## p-clients.ps1

**Skapare:** John Hammarroth.

Skriptet genererar en kommandorad per klient med kundnamn, installationssökvägar, Neptune-inställningar och instansinformation. För PUD används även SQL-servern och databasnamnen. Resultatet visas i konsolen eller sparas i en textfil. **Skriptet installerar inte klienterna och kör inga MSI-filer.**

Kör i PowerShell från katalogen där skriptet finns och ersätt värdena med dem som gäller för miljön:

```powershell
.\p-clients.ps1 -Customer 'BIGRAM' -SqlServer 'SQL01'
```

För att spara resultatet:

```powershell
.\p-clients.ps1 -Customer 'BIGRAM' -SqlServer 'SQL01' `
    -Version '26100' -InstanceId '1' `
    -BasePath 'C:\Visma\Programs' -OutFile '.\client-params.txt'
```

`OutFile` skrivs över om filen redan finns; katalogen måste finnas. Utan `OutFile` skrivs resultatet till konsolen. Utdata innehåller rubrikerna `PPP`, `PUD` och `PFH` samt en kommandorad efter varje rubrik.

| Parameter | Beskrivning |
|---|---|
| `Customer` | Obligatoriskt kundnamn, som används i bland annat sökvägar, anslutningsnamn och databasnamn. |
| `SqlServer` | SQL-server för PUD. Standardvärdet `SQL-SERVER-NAME` är en platshållare och bör ersättas. |
| `Version` | Versionsnummer i MSI-filnamnen. Standard: `26100`. |
| `InstanceId` | Instans-ID för MSI-egenskaper och transform. Standard: `1`. |
| `BasePath` | Grundsökväg för klienter och Neptune. Standard: `C:\Visma\Programs`. |
| `OutFile` | Valfri sökväg för textfilen med kommandona. |

Granska utdata och verifiera installationsvärden, MSI-filer och instanstransform mot installationens instruktioner innan kommandona används separat. De genererade raderna hänvisar till MSI-filer i den aktuella arbetskatalogen, använder tyst installation (`/qn`) och anger loggfilerna `PPP_Win.log`, `PUD_Win.log` och `PFH_Win.log`. Mer hjälp finns via `Get-Help .\p-clients.ps1 -Full`.

## FolderSettings.ps1

**Skriptet säkerhetskopierar inte filernas innehåll.** Använd separat säkerhetskopiering för data.

### Grafiskt gränssnitt

Starta `FolderSettingsGui.ps1` i Windows PowerShell 5.1. Gränssnittet begär administratörsbehörighet om det inte redan körs som administratör. `FolderSettings.ps1` måste ligga kvar i samma katalog; GUI:t anropar originalskriptet och ersätter eller ändrar det inte.

Välj **Backup**, ange mappen och en lokal backupkatalog utanför den. GUI:t skapar automatiskt ett XML-filnamn från mappsökvägen, till exempel `c:\test\test` blir `c-test.test.xml`, och skapar katalogen vid behov. Standardkatalogen är samma katalog som skriptet; välj en annan om den är en nätverkssökväg, ligger i mappen som säkerhetskopieras eller inte är skrivbar. Den genererade sökvägen visas före körningen och i loggen. Befintliga backuper skrivs inte över: flytta eller byt namn på den gamla filen, eller välj en annan backupkatalog. Olika mappsökvägar kan ge samma filnamn eftersom både punkter och mappseparatorer blir punkter.

Välj **Restore** och en befintlig XML-fil för återställning. Mappsökvägen är valfri; om den anges måste den stämma med sökvägen i backupen. Använd **Preview only (WhatIf)** för att förhandsgranska innan en ändring genomförs; ingen XML-fil eller backupkatalog skapas i förhandsgranskningen. Återställning kan ändra behörigheter på alla undermappar och filer, så granska varningen och backupen noggrant.

Varje bekräftad körning skriver en tidsstämplad logg i `%ProgramData%\FolderSettings\Logs` och visar utdata i en tabell med tid, källa och meddelande. Tiden visas som `år-månad-dag timmar:minuter:sekunder`. Tabellen visar de senaste 5 000 raderna; den fullständiga loggen sparas i filen. Normalt visas åtgärden, resultatet och eventuella fel utan PowerShell-spårning. Eftersom originalskriptet inte rapporterar varje enskilt återställningssteg visar standardloggen inte vilka steg som slutfördes före ett fel. Markera **Detailed logging** före körningen för att även inkludera PowerShell-spårning och tekniska detaljer i både tabellen och loggfilen. Spårningen kan ge stora loggar och visar exekverade skriptrader, inte nödvändigtvis varje fils individuella resultat. Skydda både backup- och loggkatalogen mot obehörig åtkomst. Om loggen inte kan skapas startas inte åtgärden; ett skrivfel under körning visas i fönstret.

### Viktigt före återställning

**Återställning ändrar behörigheter på hela mappträdet.** Alla befintliga undermappar och filer återställs till att ärva behörigheter från den återställda mappen: uttryckliga behörigheter och blockerad arvtagning tas bort. Barnobjektens ägare behålls. Behörigheter som gäller enbart själva mappen ärvs inte av undermappar och filer.

Återställningen är inte transaktionell. Om ett steg misslyckas kan tidigare ändringar redan ha genomförts. Kontrollera konsekvenserna och testa först i en labbmiljö. Kör `-WhatIf` för att se den planerade ändringen utan att utföra den.

### Förutsättningar

- Windows PowerShell 5.1 på Windows, startat **som administratör**, på den dator där mappen och delningarna finns.
- PowerShell-modulen `SmbShare` och tillgång till `icacls.exe`.
- En befintlig lokal mapp med absolut sökväg, exempelvis `D:\Application\Data`. Volymens rot, nätverkssökvägar, junctions och symboliska länkar kan inte användas som målmapp.
- En befintlig katalog för XML-filen, utanför den mapp som säkerhetskopieras. Välj ett nytt filnamn: en befintlig backup skrivs inte över.
- Vid säkerhetskopiering av granskningsinställningar krävs behörigheten **Hantera gransknings- och säkerhetslogg**. Återställning av ägare kan även kräva **Återställ filer och kataloger**.

### Säkerhetskopiera inställningar

Öppna Windows PowerShell som administratör och gå till katalogen där skriptet ligger. Anpassa sökvägarna:

```powershell
cd C:\Scripts\VismaExtra
.\FolderSettings.ps1 -Mode Backup `
    -FolderPath 'D:\Application\Data' `
    -XmlPath 'C:\Backups\Data-settings.xml'
```

Kommandot sparar mappens ägare, grupp, DACL och arvsinställningar samt säkerhetsbeskrivning och stödda inställningar för direkta SMB-delningar i en XML-fil. Om inga sådana delningar finns sparas en backup utan delningar.

För att även inkludera mappens granskningsinställningar (SACL), ange `-IncludeAudit` vid säkerhetskopieringen:

```powershell
.\FolderSettings.ps1 -Mode Backup `
    -FolderPath 'D:\Application\Data' `
    -XmlPath 'C:\Backups\Data-settings-with-audit.xml' `
    -IncludeAudit
```

Skydda XML-filen mot obehörig åtkomst och ändring. Den innehåller säkerhetsinställningar och kontonas SID. Återställ bara en backup som du litar på.

### Återställ inställningar

Mappen måste redan finnas på **samma lokala sökväg** som sparades i XML-filen. Innehållet måste återställas separat. Kör på målservern och granska först den planerade ändringen:

```powershell
.\FolderSettings.ps1 -Mode Restore `
    -XmlPath 'C:\Backups\Data-settings.xml' -WhatIf
```

När du har verifierat rätt backup, målmapp och konsekvenser, kör utan `-WhatIf`:

```powershell
.\FolderSettings.ps1 -Mode Restore `
    -XmlPath 'C:\Backups\Data-settings.xml'
```

Bekräfta när PowerShell frågar. Skriptet återställer och verifierar mappens NTFS-säkerhet, återställer behörigheter på barnobjekten och skapar eller uppdaterar därefter de sparade SMB-delningarna. Delningar som inte finns i backupen lämnas oförändrade. Om ett sparat delningsnamn redan används för en annan sökväg eller en delning som inte stöds avbryts återställningen innan ändringar görs.

Återställning till en annan dator stöds om samma lokala sökväg finns där. Kontonas SID återställs oförändrade; lokala konton från källdatorn kanske inte kan lösas upp eller ge åtkomst på måldatorn. Ärvda behörigheter beror på den aktuella överordnade mappens ACL. Kontrollera behörigheter och åtkomst efter återställning.

### Parametrar

| Parameter | Användning |
|---|---|
| `-Mode` | Obligatorisk: `Backup` eller `Restore`. |
| `-FolderPath` | Lokal mapp som ska säkerhetskopieras. Vid återställning är parametern valfri men måste, om den anges, matcha sökvägen i XML-filen. |
| `-XmlPath` | Obligatorisk: sökväg till XML-filen som ska skapas eller läsas. |
| `-IncludeAudit` | Inkluderar SACL vid säkerhetskopiering. Vid återställning används valet som sparats i XML-filen; parametern ignoreras. |
| `-WhatIf` | Visar den planerade skrivningen eller återställningen utan att utföra den. |
| `-Confirm` | Begär bekräftelse före åtgärden. |

### Begränsningar

- Skriptet sparar inte innehåll, individuella ACL:er på barnobjekt eller den överordnade mappens ACL.
- Endast SMB-delningar som pekar direkt på målmappen omfattas. DFS, klustrade, administrativa och tillfälliga delningar samt serverövergripande SMB-konfiguration ingår inte. Upptäcks en direkt delning som inte stöds avbryts säkerhetskopieringen.
- Junctions och symboliska länkar under målmappen får sina behörigheter återställda som länkar, men skriptet följer dem inte.
- Stödet för enskilda SMB-inställningar beror på målserverns `SmbShare`-modul. Återställningen kan avbrytas om sparade inställningar inte stöds eller verifieringen misslyckas.
