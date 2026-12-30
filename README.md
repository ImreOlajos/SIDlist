# SIDlist

SIDlist scans the current directory and its subdirectories for Commodore 64
SID files and exports their metadata, including SID v5 fields, to text and CSV
reports.

## Requirements and usage

Install Perl and [Audio::SID 5.00 or newer](https://github.com/ImreOlajos/Audio-SID_Perl).
From the directory containing your SID collection, run:

```powershell
perl C:\path\to\SIDlist.pl
```

The script writes `SIDlist.txt` and `SIDlist.csv` in Windows-1252, plus
`SIDlist_UTF8.txt` and `SIDlist_UTF8.csv` in UTF-8. Existing reports with
those names are overwritten.

If present, `DOCUMENTS\Songlengths.txt`, `DOCUMENTS\Songlengths.md5`, and
`DOCUMENTS\STIL.txt` supplement the reports with song lengths and STIL
entries. External song lengths take precedence in `SONGLEN`; embedded v5
lengths are also reported separately.
