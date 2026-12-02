# VismaExtra

En samling skript. [`FolderSettings.ps1`](FolderSettings.ps1) säkerhetskopierar och återställer NTFS-säkerhet för en lokal mapp och inställningar för SMB-delningar som pekar direkt på mappen.

**Skriptet säkerhetskopierar inte filernas innehåll.** Använd separat säkerhetskopiering för data.

## Viktigt före återställning

**Återställning ändrar behörigheter på hela mappträdet.** Alla befintliga undermappar och filer återställs till att ärva behörigheter från den återställda mappen: uttryckliga behörigheter och blockerad arvtagning tas bort. Barnobjektens ägare behålls. Behörigheter som gäller enbart själva mappen ärvs inte av undermappar och filer.

Återställningen är inte transaktionell. Om ett steg misslyckas kan tidigare ändringar redan ha genomförts. Kontrollera konsekvenserna och testa först i en labbmiljö. Kör `-WhatIf` för att se den planerade ändringen utan att utföra den.

## Förutsättningar

- Windows PowerShell 5.1 på Windows, startat **som administratör**, på den dator där mappen och delningarna finns.
- PowerShell-modulen `SmbShare` och tillgång till `icacls.exe`.
- En befintlig lokal mapp med absolut sökväg, exempelvis `D:\Application\Data`. Volymens rot, nätverkssökvägar, junctions och symboliska länkar kan inte användas som målmapp.
- En befintlig katalog för XML-filen, utanför den mapp som säkerhetskopieras. Välj ett nytt filnamn: en befintlig backup skrivs inte över.
- Vid säkerhetskopiering av granskningsinställningar krävs behörigheten **Hantera gransknings- och säkerhetslogg**. Återställning av ägare kan även kräva **Återställ filer och kataloger**.

## Säkerhetskopiera inställningar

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

## Återställ inställningar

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

## Parametrar

| Parameter | Användning |
|---|---|
| `-Mode` | Obligatorisk: `Backup` eller `Restore`. |
| `-FolderPath` | Lokal mapp som ska säkerhetskopieras. Vid återställning är parametern valfri men måste, om den anges, matcha sökvägen i XML-filen. |
| `-XmlPath` | Obligatorisk: sökväg till XML-filen som ska skapas eller läsas. |
| `-IncludeAudit` | Inkluderar SACL vid säkerhetskopiering. Vid återställning används valet som sparats i XML-filen; parametern ignoreras. |
| `-WhatIf` | Visar den planerade skrivningen eller återställningen utan att utföra den. |
| `-Confirm` | Begär bekräftelse före åtgärden. |

## Begränsningar

- Skriptet sparar inte innehåll, individuella ACL:er på barnobjekt eller den överordnade mappens ACL.
- Endast SMB-delningar som pekar direkt på målmappen omfattas. DFS, klustrade, administrativa och tillfälliga delningar samt serverövergripande SMB-konfiguration ingår inte. Upptäcks en direkt delning som inte stöds avbryts säkerhetskopieringen.
- Junctions och symboliska länkar under målmappen får sina behörigheter återställda som länkar, men skriptet följer dem inte.
- Stödet för enskilda SMB-inställningar beror på målserverns `SmbShare`-modul. Återställningen kan avbrytas om sparade inställningar inte stöds eller verifieringen misslyckas.
