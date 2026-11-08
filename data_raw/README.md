# `data_raw/`

### Death data

**These files live in `../data_private/mcod_raw/`, not in this folder**, and are not shared.

- All restricted-use files in `data_private/mcod_raw` come from the [National Center for Health Statistics](https://www.cdc.gov/nchs/nvss/nvss-restricted-data.htm). These are restricted-use data and are available through [a data request to the NCHS](https://www.cdc.gov/nchs/nvss/nvss-restricted-data.htm#anchor_1553801903). These files are unaltered and appear as follows:

```
> tree .
.
├── MULT1999.AllCnty.zip
├── MULT2000.AllCnty.zip
├── MULT2001.AllCnty.zip
├── MULT2002.USPSAllCnty.zip
├── MULT2003.USPSAllCnty.zip
├── MULT2004.USPSAllCnty.zip
├── MULT2005.USPSAllCnty.zip
├── MULT2006.USPSAllCnty.zip
├── MULT2007.USPSAllCnty.zip
├── MULT2008.USPSAllCnty.zip
├── MULT2009.USAllCnty.txt.zip
├── MULT2010.USPSAllCnty.zip
├── MULT2011.USPSAllCnty.zip
├── MULT2012.USPSAllCnty.zip
├── MULT2013.USPSAllCnty.zip
├── MULT2014.USPSAllCnty.zip
├── MULT2015.USPSAllCnty.zip
├── MULT2016.USPSAllCnty.zip
├── MULT2017.USPSAllCnty.zip
├── MULT2018.USAllCnty.zip
├── MULT2019.USAllCnty.zip
├── MULT2020.USAllCnty.zip
├── MULT2021US.AllCnty.txt.zip
├── MULT2022US.AllCnty.txt.zip
├── MULT2023.US.AllCounty.txt.zip
└── MULT2024.US.AllCounty.txt.zip
```

### Population files

- Population estimates for 1999 through 2024 are in the `us.1990_2024.20ages.adjusted.txt.gz` file, which was downloaded from the [SEER website](https://seer.cancer.gov/popdata/download.html#19) on 3/2/2026. ([Data dictionary](https://seer.cancer.gov/popdata/popdic.html))

### Centers of Population

- Downloaded from [US Census](https://www2.census.gov/geo/docs/reference/cenpop2020/CenPop2020_Mean_ST.txt) on 8/9/2026.
