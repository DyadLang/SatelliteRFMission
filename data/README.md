# Public reference data

All files come from public NASA and NOAA documents. Copies of the documents are in [`ref/`](../ref/).

| File | Source | How it was made |
|---|---|---|
| `jpss1_antenna_gain.csv` | [JPSS-1 High Rate Data commissioning report](../ref/JPSS-1_HRD_Commissioning_NASA_DRL_2018_draft.pdf), NASA Direct Readout Laboratory, 2018 (draft), antenna pattern plot at 7.812 GHz | Read from the plot. Mean of the two published cuts, on both sides of nadir. The Suomi NPP report has the same plot |
| `jpss1_antenna_min_gain.csv` | [JPSS-1 HRD RF ICD](../ref/JPSS-1_HRD_RF_ICD_470-REF-00184_RevA_2015.pdf), 470-REF-00184 Rev A, 2015, Figure B-1, "Measured HRD Antenna ATP Gain Data" | Read from the plot with `scripts/digitize/digitize_min_gain.py`. The lowest gain in all directions around the antenna, before and after the environment tests |
| `jpss1_antenna_max_gain.csv` | The same figure | The highest gain, read with `scripts/digitize/digitize_more_passes.py` |
| `aqua_antenna_gain.csv` | [Aqua Direct Broadcast interface document](../ref/Aqua_DB_IDD_GSFC-422-11-19-11_2002.pdf), GSFC 422-11-19-11, 2002, Figure B-1, "Average" | Read from the plot by eye, about 0.3 dB. It agrees with the 6.8, −7.2 and −4.1 dBi of the budget table |
| `pass_2018-09-13.csv` and 3 more | The same report, signal level and elevation plots of four passes | Read from the plots. One row for each pixel column |
| `pass_jpss1_2018-03-11.csv` | The same report, Figure 3 | `scripts/digitize/digitize_more_passes.py` |
| `pass_snpp_*.csv`, `pass_aqua_2011-11-26.csv` | [Suomi NPP High Rate Data commissioning report](../ref/SNPP_HRD_Commissioning_NASA_DRL_2011_draft.pdf), NASA Direct Readout Laboratory, 2011 (draft), Figures 3, 4 and 9 to 11 | `scripts/digitize/digitize_more_passes.py` |

The Suomi NPP report also shows two passes from a second station (Oregon State University). We do not use them, because the report does not give the G/T of that station.

The script for the first files is `scripts/digitize/digitize.py`. As a check, the signal range of the first pass is 11.3 dB, which is the value in the report's Table 3. For two other passes our range is larger than the table value (14.5 and 10.6 dB, 16.4 and 11.1 dB), because the plots also show the low signal near the horizon.

The numbers in `dyad/JPSS1BudgetTest.dyad` and `dyad/AquaBudget*Test.dyad` come from:

- [JPSS-1 Spacecraft High Rate Data to Direct Broadcast Stations Radio Frequency Interface Control Document](../ref/JPSS-1_HRD_RF_ICD_470-REF-00184_RevA_2015.pdf), 470-REF-00184 Rev A, 2015, Figure A-1.
- [Aqua Direct Broadcast interface document](../ref/Aqua_DB_IDD_GSFC-422-11-19-11_2002.pdf), GSFC 422-11-19-11, 2002.

The power and the circuit loss of Suomi NPP in `src/mission/validation.jl` come from its [interface document](../ref/SNPP_HRD_RF_ICD_CH02.pdf), GSFC 429-03-02-24.

The coastline on the explorer page is from Natural Earth (public domain).
