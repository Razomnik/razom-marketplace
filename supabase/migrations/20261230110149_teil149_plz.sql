-- RAZOM · Teil 149: Mittelpunkte der deutschen Postleitzahlen für die geschätzte Entfernung zum Termin (razom_way).
-- Quelle: GeoNames (https://www.geonames.org, download.geonames.org/export/zip/DE.zip), Lizenz CC BY 4.0; je Postleitzahl der Median der Orte.
-- Läuft beim Merge automatisch, nach 20261230100149 (legt die Tabelle an). Mehrfach ausführbar.
insert into public.geo_plz (plz, place, lat, lon)
select split_part(z, '|', 1), split_part(z, '|', 2), split_part(z, '|', 3)::double precision, split_part(z, '|', 4)::double precision
  from regexp_split_to_table($plz$01053|Commerzbank AG|51.056|13.732
01054|Sächsische Aufbaubank|51.038|13.743
01055|Dresdner Druck-u.Verlagshaus GmbH &Co.KG Unternehmensbereich Zeitungen|51.057|13.729
01056|Finanzamt Dresden - Nord|51.035|13.740
01057|HUK-Coburg|51.046|13.739
01058|AOK Sachsen - Die Gesundheitskasse|51.047|13.727
01059|Deutsche Telekom AG, GSUS|51.083|13.726
01060|Mitteldeutscher Rundfunk Landesfunkhaus Sachsen|51.104|13.771
01062|Technische Universität|51.029|13.724
01063|Deutsche Post AG HR Service Germany|51.033|13.707
01064|ENSO Energie Sachsen Ost AG|51.039|13.733
01065|DREWAG - Stadtwerke Dresden GmbH|51.039|13.733
01067|Dresden Innere Altstadt|51.055|13.727
01069|Dresden|51.043|13.737
01070|Deutsche Post AG HR Service Germany|51.033|13.707
01095|Ministerpräsident des Freistaates Sachsen|51.057|13.749
01097|Dresden|51.071|13.740
01099|Dresden|51.078|13.805
01108|Weixdorf|51.156|13.783
01109|Dresden|51.117|13.748
01127|Dresden|51.079|13.721
01129|Dresden|51.097|13.736
01139|Dresden|51.084|13.698
01156|Dresden Gompitz, Pennrich|51.050|13.621
01157|Dresden|51.071|13.673
01159|Dresden|51.045|13.700
01169|Dresden|51.044|13.674
01187|Dresden|51.028|13.694
01189|Dresden|51.013|13.702
01213|Agentur für Arbeit Dresden|51.041|13.720
01217|Dresden|51.017|13.742
01219|Dresden|51.021|13.768
01237|Dresden|51.013|13.799
01239|Dresden|50.998|13.785
01255|R + V Versicherung Filialdirektion Dresden|51.053|13.783
01257|Dresden|51.009|13.826
01259|Dresden|50.997|13.848
01264|Finanzamt Dresden - Süd|51.035|13.740
01277|Dresden|51.035|13.801
01279|Dresden|51.032|13.818
01303|ZBI GmbH|51.054|13.761
01304|Universitätsklinikum Carl Gustav Carus der TU Dresden|51.052|13.777
01305|Ostsächsische Sparkasse Dresden|51.054|13.759
01307|Dresden|51.054|13.769
01309|Dresden|51.049|13.795
01324|Dresden|51.069|13.851
01326|Dresden|51.054|13.816
01328|Dresden|51.041|13.908
01332|Amazon FC WRO2|51.178|13.842
01333|Deutsche Post AG Niederlassung BRIEF Dresden|51.180|13.838
01445|Radebeul|51.106|13.661
01454|Wachau|51.136|13.909
01458|Ottendorf-Okrilla|51.183|13.833
01465|Dresden Langebrück|51.138|13.853
01468|Moritzburg|51.159|13.680
01471|Radeburg|51.215|13.728
01477|Arnsdorf|51.094|13.992
01558|Großenhain|51.289|13.534
01561|Priestewitz|51.300|13.656
01585|Agentur für Arbeit Riesa|51.307|13.285
01587|Riesa|51.299|13.285
01589|Riesa|51.303|13.310
01591|Riesa|51.300|13.300
01594|Hirschstein|51.251|13.307
01609|Nauwalde|51.396|13.401
01612|Nünchritz|51.300|13.386
01616|Strehla|51.352|13.227
01619|Zeithain|51.361|13.398
01623|Lommatzsch|51.152|13.311
01640|Coswig|51.132|13.583
01662|Meißen|51.165|13.486
01665|Diera-Zehren|51.095|13.425
01683|Heynitz|51.082|13.360
01689|Niederau|51.155|13.569
01705|Freital|51.002|13.649
01723|Wilsdruff|51.052|13.537
01728|Bannewitz|50.993|13.717
01730|Klinik Bavaria|50.946|13.771
01731|Kreischa|50.945|13.755
01734|Rabenau|50.965|13.643
01737|Tharandt|50.979|13.524
01738|Dorfhain|50.933|13.567
01744|Dippoldiswalde|50.896|13.669
01762|Schmiedeberg|50.827|13.626
01768|Reinhardtsgrimma|50.852|13.780
01773|Altenberg|50.766|13.753
01774|Pretzschendorf|50.900|13.557
01776|Hermsdorf/Erzgebirge|50.750|13.633
01778|Geising|50.757|13.793
01793|Agentur für Arbeit Pirna|50.954|13.941
01796|Pirna|50.933|13.937
01809|Dohna|50.956|13.858
01814|Rathmannsdorf|50.924|14.149
01816|Bad Gottleuba-Berggießhübel|50.858|13.950
01819|Bahretal|50.888|13.900
01824|Gohrisch|50.910|14.077
01825|Liebstadt|50.864|13.857
01829|Stadt Wehlen|50.958|14.031
01833|Dürrröhrsdorf-Dittersbach|51.041|14.040
01844|Hohwald|51.036|14.221
01847|Lohmen|50.988|14.003
01848|Hohnstein|50.980|14.114
01855|Sebnitz|50.959|14.261
01877|Demitz-Thumitz|51.130|14.233
01896|Ohorn|51.183|14.014
01900|Bretnig-Hauswalde|51.148|14.051
01904|Steinigtwolmsdorf|51.080|14.327
01906|Burkau|51.176|14.173
01909|Großharthau|51.119|14.104
01917|Kamenz|51.268|14.094
01920|Nebelschütz|51.256|14.162
01936|Großnaundorf|51.257|13.971
01945|Grünewald|51.417|13.894
01968|Schipkau|51.530|13.951
01979|Lauchhammer|51.488|13.766
01983|Großräschen|51.605|14.071
01987|Schwarzheide|51.477|13.856
01990|Ortrand|51.379|13.760
01993|Schipkau Schipkau|51.528|13.905
01994|Schipkau|51.562|13.892
01996|Hosena|51.455|14.025
01998|Schipkau Meuro|51.546|13.912
02619|Agentur für Arbeit Bautzen|51.155|14.433
02620|Landratsamt Bautzen|51.176|14.429
02621|Finanzamt Bautzen|51.182|14.428
02625|Bautzen|51.182|14.429
02627|Hochkirch|51.182|14.535
02633|Doberschau-Gaußig|51.160|14.338
02643|Deutsche Post AG Briefzentrum Bautzen|51.190|14.459
02681|Kirschau|51.089|14.428
02689|Sohland an der Spree|51.047|14.430
02692|Obergurig|51.125|14.427
02694|Großdubrau|51.254|14.522
02699|Neschwitz|51.271|14.328
02708|Schönbach|51.069|14.658
02727|Neugersdorf|50.977|14.609
02730|Ebersbach/Sachsen|51.017|14.583
02733|Cunewalde|51.100|14.517
02736|Oppach|51.070|14.519
02739|Eibau|50.983|14.662
02742|Neusalza-Spremberg|51.032|14.549
02747|Großhennersdorf|51.022|14.750
02748|Bernstadt auf dem Eigen|51.050|14.850
02763|Zittau|50.898|14.767
02779|Hainewalde|50.905|14.694
02782|Seifhennersdorf|50.935|14.602
02785|Olbersdorf|50.873|14.770
02788|Schlegel|50.950|14.883
02791|Oderwitz|50.958|14.708
02794|Leutersdorf|50.950|14.650
02796|Jonsdorf|50.850|14.700
02797|Oybin|50.850|14.750
02799|Waltersdorf|50.870|14.650
02826|Görlitz|51.150|14.983
02827|Görlitz|51.149|14.953
02828|Görlitz|51.169|14.969
02829|Neißeaue|51.183|14.875
02894|Reichenbach/Oberlausitz|51.150|14.784
02899|Ostritz|51.041|14.915
02906|Niesky|51.292|14.700
02923|Neißeaue|51.275|14.877
02929|Rothenburg/Oberlausitz|51.364|14.946
02943|Boxberg/Oberlausitz|51.452|14.603
02953|Gablenz|51.542|14.690
02956|Rietschen|51.400|14.783
02957|Krauschwitz|51.508|14.714
02959|Schleife|51.533|14.567
02977|Hoyerswerda|51.438|14.236
02979|Elsterheide|51.508|14.267
02991|Elsterheide|51.454|14.105
02994|Bernsdorf|51.380|14.048
02997|Wittichenau|51.385|14.244
02999|Uhyst|51.367|14.400
03039|Agentur für Arbeit Cottbus|51.759|14.328
03042|Cottbus|51.761|14.354
03044|Cottbus|51.775|14.337
03046|Cottbus|51.756|14.320
03048|Cottbus|51.740|14.320
03050|Cottbus|51.732|14.335
03051|Cottbus|51.767|14.333
03052|Cottbus|51.767|14.333
03053|Cottbus|51.767|14.333
03054|Cottbus|51.767|14.333
03055|Cottbus|51.767|14.333
03058|Roggosen|51.698|14.419
03065|Deutsche Post AG Niederlassung BRIEF Cottbus|51.767|14.380
03075|Landwirtschaftskammer Nordr./Westf Abt. Tierseuchenkasse|51.987|7.634
03096|Briesen|51.821|14.231
03099|Kolkwitz|51.750|14.250
03103|Neupetershain|51.615|14.148
03116|Drebkau|51.654|14.223
03119|Welzow|51.584|14.171
03130|Bagenz|51.583|14.475
03139|Terpe|51.567|14.367
03149|Wiesengrund|51.700|14.598
03159|Döbern|51.643|14.598
03172|Lutzketal|51.936|14.608
03185|Grötsch|51.863|14.428
03197|Drewitz|51.879|14.504
03202|Luckow-Petershagen|53.243|14.257
03205|Calau|51.727|13.956
03222|Groß-Klessow|51.852|13.910
03226|Suschow|51.799|14.044
03229|Altdöbern|51.667|14.017
03238|Lichterfeld|51.608|13.683
03246|Crinitz|51.733|13.767
03249|Pahlsdorf|51.706|13.648
03253|Schönborn|51.656|13.515
04022|Sächsische Aufbaubank|51.047|13.749
04024|KEBA Gesellschaft für interne Services mbH|51.399|12.198
04056|Deutsche Post E-Post Solutions GmbH|51.351|12.404
04063|IKK classic Hauptverwaltung|51.073|13.760
04064|IKK classic Hauptverwaltung|51.073|13.760
04079|Deutsche Post AG, GB Vertrieb BRIEF GWK Direkt Marketing Center|51.344|12.394
04080|Universität Leipzig, Bereich Medizin|51.331|12.387
04081|Universität Leipzig|51.338|12.379
04082|KEBA Gesellschaft für interne Services mbH|51.399|12.198
04083|Deutsche Bank AG Airport Business Center Leipzig-Halle|51.336|12.375
04084|Allianz Versicherungs-AG Zweigniederlassung Leipzig|51.334|12.396
04086|Agentur für Arbeit Leipzig|51.375|12.323
04087|AOK PLUS - Die Gesundheitskasse für Sachsen und Thüringen|51.341|12.358
04088|Leipziger Verlags- und Druckereigesellschaft mbH & Co. KG|51.332|12.375
04089|Norisbank GmbH|51.399|12.198
04091|Industrie- u. Handelskammer zu Leipzig|51.343|12.369
04092|Stadt Leipzig Neues Rathaus|51.335|12.371
04095|Deutsche Telekom AG, T-Com, TI NL Mitte Ost|51.339|12.385
04097|HUK-Coburg|51.341|12.386
04103|Leipzig|51.340|12.383
04105|Leipzig|51.349|12.369
04107|Leipzig|51.367|12.383
04109|Leipzig|51.342|12.375
04129|Leipzig|51.367|12.391
04150|Vet Med Labor GmbH Division of IDEXX Laboratories|51.378|12.312
04151|Deutsche Rentenversicherung Mitteldeutschland|51.375|12.323
04155|Leipzig|51.367|12.383
04157|Leipzig|51.377|12.360
04158|Breitenfeld|51.404|12.342
04159|Leipzig|51.372|12.332
04160|Fressnapf Tiernahrungs GmbH|51.340|6.653
04177|Leipzig|51.343|12.323
04178|Burghausen|51.357|12.264
04179|Leipzig|51.329|12.312
04205|Leipzig|51.321|12.279
04207|Leipzig|51.312|12.308
04209|Leipzig|51.315|12.291
04227|Mey & Edlich|51.330|12.346
04229|Leipzig|51.325|12.334
04249|Leipzig|51.367|12.383
04275|Leipzig|51.367|12.383
04277|Leipzig|51.367|12.383
04279|Leipzig|51.367|12.383
04288|Leipzig|51.367|12.383
04289|Leipzig|51.367|12.383
04299|Leipzig|51.367|12.383
04310|DAVASO GmbH|51.330|12.441
04311|DAVASO GmbH|51.330|12.441
04312|DAVASO GmbH|51.330|12.441
04315|Leipzig|51.367|12.383
04316|Leipzig|51.367|12.383
04317|Leipzig|51.333|12.405
04318|Leipzig|51.333|12.419
04319|Leipzig|51.367|12.383
04328|Sellerhausen-Stünz|51.348|12.431
04329|Leipzig|51.367|12.383
04347|Leipzig|51.364|12.431
04349|Leipzig|51.367|12.383
04350|BMW|51.409|12.447
04356|Leipzig|51.367|12.383
04357|Leipzig|51.367|12.383
04360|Mitteldeutscher Rundfunk Zentrale Leipzig|51.316|12.383
04365|ista Shared services GmbH|51.401|12.404
04370|Deutsche Post AG Service Niederlassung / IT-Infrastruktur Servicegruppe Leipzig|51.413|12.292
04416|Markkleeberg|51.276|12.369
04420|Großlehna|51.304|12.196
04425|Taucha|51.383|12.483
04435|Schkeuditz|51.397|12.221
04442|Zwenkau|51.219|12.330
04451|Borsdorf|51.350|12.533
04460|Kitzen|51.222|12.223
04463|Großpösna|51.267|12.500
04509|Döbernitz|51.512|12.348
04519|Rackwitz|51.433|12.383
04523|Pegau|51.159|12.242
04539|Groitzsch|51.155|12.283
04550|Landkreis Leipzig|51.119|12.490
04552|Borna|51.124|12.496
04564|Böhlen|51.201|12.386
04565|Regis-Breitingen|51.089|12.438
04567|Kitzscher|51.164|12.553
04571|Rötha|51.198|12.415
04574|Heuersdorf|51.115|12.408
04575|Neukieritzsch|51.150|12.411
04579|Espenhain|51.189|12.479
04600|Altenburg|50.988|12.437
04603|Windischleuba|50.971|12.445
04610|Meuselwitz|51.055|12.353
04613|Lucka|51.097|12.333
04617|Tegkwitz|51.009|12.357
04618|Ziegelheim|50.933|12.589
04626|Vollmershain|50.897|12.300
04639|Gößnitz|50.889|12.433
04643|Geithain|51.055|12.697
04651|Bad Lausick|51.123|12.639
04654|Frohburg|51.057|12.557
04655|Kohren-Sahlis|51.019|12.604
04657|Narsdorf|51.017|12.717
04668|Parthenstein|51.202|12.709
04680|Zschadraß|51.131|12.810
04683|Naunhof|51.255|12.569
04685|Nerchau|51.271|12.789
04687|Trebsen/Mulde|51.283|12.750
04688|Mutzschen|51.262|12.891
04703|Leisnig|51.157|12.939
04720|Mochau|51.128|13.112
04736|Waldheim|51.073|13.020
04741|Niederstriegis|51.074|13.166
04746|Hartha|51.099|12.974
04749|Ostrau|51.200|13.167
04756|Agentur für Arbeit Oschatz|51.299|13.119
04758|Liebschützberg|51.333|13.133
04769|Sornzig-Ablaß|51.236|13.046
04774|Dahlen|51.365|12.999
04779|Wermsdorf|51.283|12.950
04808|Kühren-Burkartshain|51.399|12.805
04821|Brandis|51.336|12.610
04824|Beucha|51.323|12.562
04827|Machern|51.367|12.633
04828|Bennewitz|51.361|12.714
04838|Zschepplin|51.499|12.631
04849|Bad Düben|51.602|12.663
04855|Landratsamt Nordsachsen|51.559|13.008
04860|Dreiheide|51.561|12.975
04862|Mockrehna|51.500|12.800
04874|Belgern|51.483|13.124
04880|Elsnig|51.617|12.879
04886|Beilrode|51.567|13.067
04889|Schildau|51.457|12.930
04895|Falkenberg/Elster|51.587|13.236
04910|Elsterwerda|51.470|13.494
04916|Herzberg (Elster)|51.781|13.242
04924|Bad Liebenwerda|51.517|13.364
04928|Kahla|51.467|13.602
04931|Mühlberg (Elbe)|51.433|13.217
04932|Saathain|51.405|13.542
04934|Dreska|51.493|13.544
04936|Wehrhain|51.725|13.417
04938|Uebigau-Wahrenbrück|51.517|13.333
06073|Familienkasse Sachsen-Anhalt-Thüringen|51.497|11.967
06075|Mediengruppe Mitteldeutsche Zeitung GmbH & Co.KG|51.479|11.988
06076|envia Mitteldeutsche Energie AG Hauptdirektion Sachsen-Anhalt|51.482|11.983
06077|IHK Halle-Dessau|51.478|11.980
06089|Agentur für Arbeit Sachsen-Anhalt Süd|51.508|11.964
06090|Agentur für Arbeit Sachsen-Anhalt Süd|51.508|11.964
06091|BKK für Heilberufe|51.485|12.003
06092|Deutsche Rentenversicherung Mitteldeutschland|51.496|11.982
06094|AOK Sachsen - Anhalt|51.486|11.961
06095|Amtsgericht|51.469|11.985
06097|Universitätsklinikum Medizinische Fakultät der Martin-Luther-Universität|51.500|11.934
06098|Uni- u. Landesbibliothek Sachsen/Anhalt|51.490|11.970
06099|Martin-Luther-Universität Halle-Wittenberg|51.485|11.966
06100|Stadt Halle|51.483|11.972
06103|Finanzämter in Halle ( Saale)|51.481|11.966
06104|Druck- und Lederfarben Halle(Saale) GmbH|51.430|11.991
06105|Jobcenter Halle (Saale)|51.481|11.925
06106|Datenverarbeitungszentrum Halle GmbH|51.487|11.930
06108|Halle|51.483|11.972
06110|Halle|51.470|11.967
06112|Halle|51.475|11.997
06114|Halle|51.503|11.962
06116|Halle|51.486|12.028
06118|Halle|51.517|11.971
06120|Halle|51.508|11.884
06122|Halle|51.480|11.921
06124|Halle|51.480|11.937
06126|Halle|51.500|12.000
06128|Halle|51.451|11.949
06130|Halle|51.441|11.986
06132|Halle|51.435|11.982
06144|Apotheke Zur Rose Offizin|51.469|11.991
06145|Deutsche Post AG NL Betrieb Leipzig Betrieb Halle|51.525|12.104
06146|HUK-Coburg|51.469|11.983
06147|Zur Rose Pharma Abt. VfG|51.469|11.991
06179|Teutschenthal|51.460|11.800
06184|Gröbers|51.400|12.067
06188|Brachstedt|51.525|12.099
06193|Petersberg|51.592|11.953
06198|Neutz-Lettewitz|51.567|11.816
06217|Geusa|51.339|11.950
06231|Kötzschau|51.295|12.097
06237|Spergau|51.306|12.019
06242|Braunsbedra|51.288|11.892
06246|Knapendorf|51.376|11.899
06249|Mücheln (Geiseltal)|51.300|11.800
06252|Hunkemöller|51.347|12.169
06254|Zweimen|51.359|12.128
06255|Schafstädt|51.366|11.785
06258|Schkopau Schkopau|51.400|11.983
06259|Frankleben|51.311|11.929
06268|Obhausen|51.339|11.619
06279|Farnstädt|51.435|11.647
06291|Finanzamt Eisleben|51.519|11.551
06295|Bischofrode|51.521|11.572
06308|Siersleben|51.583|11.500
06311|Helbra|51.550|11.500
06313|Wimmelburg|51.533|11.483
06317|Amsdorf|51.475|11.682
06318|Wansleben am See|51.467|11.750
06333|Walbeck|51.672|11.436
06343|Mansfeld|51.588|11.398
06347|Ihlewitz|51.621|11.684
06348|Großörner|51.615|11.490
06359|Landkreis Anhalt-Bitterfeld|51.732|11.978
06366|Köthen|51.752|11.971
06369|Cosa|51.717|11.992
06385|Aken|51.853|12.045
06386|Quellendorf|51.772|12.095
06388|Gröbzig|51.682|11.937
06400|Salzlandkreis|51.795|11.745
06406|Bernburg|51.795|11.740
06408|Poley|51.765|11.800
06420|Lebendorf|51.667|11.808
06425|Beesenlaublingen|51.706|11.675
06429|Neugattersleben|51.842|11.778
06449|Westdorf|51.767|11.450
06456|Drohndorf|51.709|11.539
06458|Hausneindorf|51.850|11.261
06463|Reinstedt|51.736|11.322
06464|Frose|51.796|11.379
06466|Gatersleben|51.822|11.287
06467|Hoym|51.783|11.312
06469|Nachterstedt|51.801|11.335
06484|Quedlinburg|51.826|11.190
06493|Harzgerode|51.616|11.143
06502|Warnstedt|51.757|11.072
06507|Gernrode|51.690|11.050
06526|Sangerhausen|51.523|11.285
06528|Pölsfeld|51.494|11.277
06536|Wolfsberg|51.498|11.076
06537|Tilleda|51.428|11.091
06542|Niederröblingen|51.425|11.398
06543|Pansfelde|51.625|11.295
06547|Stolberg (Harz)|51.567|10.950
06553|Bußgeldstelle|51.367|11.294
06556|Bretleben|51.364|11.292
06567|Esperstedt|51.352|11.139
06571|Gehofen|51.299|11.373
06577|Hauteroda|51.271|11.217
06578|Bilzingsleben|51.283|11.133
06618|Schönburg|51.110|11.848
06628|Taugwitz|51.125|11.704
06632|Branderoda|51.245|11.767
06636|Weischütz|51.223|11.669
06638|Karsdorf|51.271|11.658
06642|Reinsdorf|51.266|11.546
06647|Bad Bibra|51.204|11.538
06648|Herrengosserstedt|51.129|11.500
06667|Stößen|51.201|11.935
06679|Hohenmölsen|51.188|12.077
06682|Trebnitz|51.120|12.033
06686|Starsiedel|51.222|12.109
06688|Großkorbetha|51.260|12.030
06712|Göbitz|51.032|12.137
06721|Osterfeld|51.077|11.934
06722|Weickelsdorf|51.039|11.985
06724|Weißenborn|51.010|12.225
06725|Profen|51.118|12.206
06727|Döbris|51.090|12.115
06729|Rehmsdorf|51.061|12.214
06731|Bitterfeld-Wolfen|51.623|12.268
06749|Friedersdorf|51.633|12.336
06766|Thalheim|51.657|12.248
06773|Gräfenhainichen|51.758|12.535
06774|Krina|51.638|12.487
06779|Salzfurtkapelle|51.718|12.249
06780|Sandersdorf Heideloh|51.620|12.128
06785|Kakau|51.804|12.429
06786|Griesen|51.831|12.444
06791|Zschornewitz|51.724|12.376
06792|Sandersdorf Sandersdorf|51.627|12.253
06794|Sandersdorf|51.617|12.233
06796|Brehna|51.558|12.213
06800|Altjeßnitz|51.687|12.311
06803|Greppin|51.647|12.301
06804|Burgkemnitz|51.678|12.373
06808|Holzweißig|51.598|12.308
06809|Petersroda|51.573|12.276
06838|Agentur für Arbeit Sachsen-Anhalt Ost|51.841|12.232
06839|Agentur für Arbeit Sachsen-Anhalt Ost|51.838|12.220
06842|Dessau|51.823|12.260
06844|Dessau|51.844|12.248
06846|Dessau|51.833|12.250
06847|Dessau|51.822|12.192
06849|Dessau|51.808|12.241
06861|Dessau-Roßlau|51.833|12.250
06862|Rodleben|51.896|12.201
06868|Hundeluft|51.981|12.350
06869|Köselitz|51.926|12.487
06886|Lutherstadt Wittenberg|51.874|12.606
06888|Dabrun|51.859|12.725
06889|Lutherstadt Wittenberg|51.874|12.606
06895|Zahna|51.930|12.770
06896|Schmilkendorf|51.930|12.598
06901|Wartenburg|51.783|12.698
06905|Korgau|51.685|12.735
06909|Trebitz|51.717|12.800
06917|Jessen (Elster) Grabo|51.808|12.956
06918|Listerfehrda|51.883|12.894
06922|Plossig|51.697|12.937
06925|Annaburg|51.733|13.023
06926|Buschkuhnsdorf|51.806|13.124
06928|Linda (Elster)|51.850|13.117
07318|Saalfeld/Saale|50.609|11.316
07330|Marktgölitz|50.545|11.359
07333|Unterwellenborn|50.650|11.433
07334|Goßwitz|50.639|11.466
07336|Könitz|50.660|11.486
07338|Hohenwarte|50.592|11.483
07343|Wurzbach|50.464|11.538
07349|Lehesten|50.474|11.452
07356|Neundorf (bei Lobenstein)|50.463|11.597
07366|Blankenberg|50.409|11.708
07368|Saalburg-Ebersdorf|50.513|11.675
07381|Bodelwitz|50.700|11.633
07387|Krölpa|50.672|11.519
07389|Knau|50.650|11.647
07407|Remda-Teichel|50.764|11.356
07422|Rottenbach|50.682|11.274
07426|Bechstedt|50.655|11.133
07427|Schwarzburg|50.643|11.192
07429|Rohrbach|50.617|11.217
07497|Deutsche Rentenversicherung Bund|50.873|12.083
07499|Deutsche Post AG Niederlassung BRIEF Gera|50.907|12.073
07541|Agentur für Arbeit Thüringen Ost|50.870|12.084
07543|Agentur für Arbeit Thüringen Ost|50.873|12.084
07545|Gera|50.878|12.082
07546|Gera|50.890|12.102
07548|Gera|50.867|12.083
07549|Gera|50.841|12.076
07551|Gera|50.841|12.107
07552|Gera|50.867|12.083
07554|Hirschfeld|50.924|12.167
07557|Hundhaupten|50.800|12.033
07570|Harth-Pöllnitz Grochwitz|50.760|12.005
07580|Reichstädt|50.819|12.208
07584|Bitburger Brauerei Th. Simon GmbH|50.930|12.014
07586|Bad Köstritz|50.915|12.000
07589|Münchenbernsdorf|50.797|11.932
07607|Heideland|50.984|11.893
07613|Seifartsdorf|50.957|11.965
07616|Nausnitz|50.950|11.756
07619|Mertendorf|51.021|11.802
07629|Hermsdorf|50.876|11.886
07639|Tautenhain|50.924|11.880
07646|Albersdorf|50.833|11.754
07737|Friedrich-Schiller-Universität|50.930|11.589
07738|Deutsches Patentamt Außenstelle Jena|50.928|11.583
07739|JENOPTIK AG|50.928|11.581
07740|Klinikum der Friedrich-Schiller-Universität|50.922|11.585
07743|Jena|50.933|11.587
07745|Jena|50.893|11.585
07747|Jena|50.890|11.609
07749|Jena|50.943|11.603
07751|Bucha|50.878|11.629
07768|Freienorla|50.800|11.558
07774|Thierschneck|51.033|11.721
07778|Lehesten|51.000|11.650
07806|Neustadt an der Orla|50.714|11.740
07819|Miesitz|50.733|11.833
07907|Oettersdorf|50.625|11.817
07919|Mühltroff|50.572|11.908
07922|Tanna|50.495|11.857
07924|Ziegenrück|50.608|11.695
07926|Gefell|50.441|11.859
07927|Hirschberg|50.405|11.818
07929|Saalburg-Ebersdorf|50.492|11.700
07937|Zadelsdorf|50.653|11.961
07950|Triebes|50.703|11.996
07952|Pausa|50.587|12.044
07955|Auma|50.718|11.907
07957|Langenwetzendorf|50.693|12.089
07958|Hohenleuben|50.711|12.054
07973|Greiz|50.658|12.199
07980|Wildetaube|50.715|12.125
07985|Vogtländisches Oberland|50.600|12.130
07987|Mohlsdorf|50.670|12.265
07989|Teichwolframsdorf|50.721|12.247
08037|Agentur für Arbeit Zwickau|50.720|12.484
08048|Volkswagen Sachsen GmbH|50.795|12.484
08056|Zwickau|50.711|12.493
08058|Zwickau|50.744|12.478
08060|Zwickau|50.719|12.460
08062|Zwickau|50.691|12.473
08064|Zwickau|50.675|12.471
08066|Zwickau|50.732|12.525
08080|Deutsche Post AG Niederlassung BRIEF Zwickau|50.691|12.564
08081|Amazon FC PRG 2|50.669|12.364
08107|Hartmannsdorf bei Kirchberg|50.622|12.524
08112|Wilkau-Haßlau|50.675|12.515
08115|Lichtentanne|50.693|12.426
08118|Hartenstein|50.667|12.671
08132|Mülsen|50.750|12.570
08134|Wildenfels|50.648|12.601
08141|Reinsdorf|50.698|12.556
08144|Hirschfeld|50.633|12.467
08147|Crinitzberg|50.567|12.508
08209|Auerbach/Vogtland|50.492|12.417
08223|Neustadt/Vogtland|50.458|12.348
08228|Rodewisch|50.531|12.413
08233|Treuen|50.542|12.303
08236|Ellefeld|50.484|12.389
08237|Steinberg|50.539|12.478
08239|Bergen|50.471|12.274
08248|Klingenthal/Sachsen|50.367|12.467
08258|Markneukirchen|50.311|12.329
08261|Schöneck/Vogtland|50.383|12.317
08262|Morgenröthe-Rautenkranz|50.440|12.490
08265|Erlbach|50.317|12.367
08267|Zwota|50.351|12.422
08269|Hammerbrücke|50.435|12.415
08280|Aue|50.590|12.707
08289|Schneeberg|50.595|12.641
08294|Lößnitz|50.622|12.732
08297|Zwönitz|50.630|12.810
08301|Schlema|50.598|12.659
08304|Schönheide|50.505|12.522
08309|Eibenstock|50.494|12.600
08312|Lauter/Sachsen|50.567|12.733
08315|Bernsbach|50.576|12.768
08318|Hundshübel|50.544|12.571
08321|Zschorlau|50.567|12.650
08324|Bockau|50.542|12.686
08325|Carlsfeld, Erzgebirge|50.517|12.600
08326|Sosa|50.499|12.651
08328|Stützengrün|50.533|12.533
08340|Schwarzenberg/Erzgebirge|50.552|12.787
08344|Grünhain|50.580|12.807
08349|Erlabrunn|50.453|12.709
08352|Raschau|50.531|12.833
08355|Rittersgrün|50.480|12.793
08359|Breitenbrunn/Erzgebirge|50.467|12.767
08371|Glauchau|50.820|12.545
08373|Remse|50.850|12.567
08393|Schönberg|50.847|12.465
08396|Waldenburg|50.880|12.550
08412|Leubnitz|50.730|12.366
08427|Fraureuth|50.700|12.350
08428|Langenbernsdorf|50.756|12.327
08432|Steinpleis|50.714|12.400
08439|Langenhessen|50.763|12.371
08451|Crimmitschau|50.809|12.346
08459|Neukirchen/Pleiße|50.800|12.367
08468|Reichenbach/Vogtland|50.623|12.338
08485|Lengenfeld|50.569|12.364
08491|Netzschkau|50.599|12.247
08496|Neumark|50.660|12.356
08499|Mylau|50.619|12.265
08520|Agentur für Arbeit Plauen|50.497|12.123
08523|Plauen|50.494|12.135
08525|Plauen|50.511|12.130
08527|Plauen|50.493|12.127
08529|Plauen|50.492|12.178
08538|Burgstein|50.437|12.011
08539|Mehltheuer|50.545|12.037
08541|Neuensalz|50.485|12.219
08543|Pöhl|50.550|12.183
08547|Jößnitz|50.500|12.133
08548|Syrau|50.543|12.079
08606|Tirpersdorf|50.415|12.169
08626|Adorf|50.335|12.213
08645|Bad Elster|50.282|12.234
08648|Bad Brambach|50.217|12.317
09028|Chemnitz, Sachsen|50.833|12.917
09030|Chemnitz, Sachsen|50.833|12.917
09091|Agentur für Arbeit Chemnitz|50.815|12.911
09092|Familienkasse Sachsen|50.815|12.911
09093|Deutsche Post AG Briefzentrum Chemnitz|50.813|12.881
09094|HUK Coburg|50.834|12.926
09095|envia Mitteldeutsche Energie AG|50.878|12.903
09096|Deutsche Telekom AG Niederlassung Chemnitz|50.810|12.905
09097|Finanzamt Chemnitz-Süd|50.819|12.906
09099|AOK - Die Gesundheitskasse|50.845|12.918
09100|Agentur für Arbeit Chemnitz|50.815|12.911
09103|Allianz Versicherungs-AG Filialdirektion Chemnitz|50.832|12.920
09105|Landesdirektion Sachsen|50.817|12.916
09106|Stadtverwaltung|50.833|12.919
09107|Technische Universität Chemnitz|50.839|12.927
09108|Bundesknappschaft|50.809|12.842
09109|Landesjustizkasse Chemnitz|50.806|12.843
09111|Chemnitz|50.835|12.922
09112|Chemnitz|50.827|12.904
09113|Chemnitz|50.851|12.895
09114|Chemnitz|50.857|12.898
09116|Chemnitz|50.821|12.884
09117|Chemnitz|50.818|12.838
09119|Chemnitz|50.820|12.906
09120|Chemnitz|50.806|12.907
09122|Chemnitz|50.794|12.887
09123|Chemnitz|50.766|12.946
09125|Chemnitz|50.796|12.920
09126|Chemnitz|50.820|12.940
09127|Chemnitz|50.828|12.959
09128|Chemnitz, Sachsen|50.833|12.917
09130|Chemnitz|50.838|12.934
09131|Chemnitz|50.833|12.917
09212|Pleißa|50.855|12.766
09217|Burgstädt|50.913|12.806
09221|Neukirchen/Erzgebirge|50.783|12.870
09224|Mittelbach bei Chemnitz|50.794|12.786
09227|Einsiedel bei Chemnitz|50.770|12.975
09228|Wittgensdorf|50.883|12.870
09231|KOMSA AG|50.885|12.803
09232|Hartmannsdorf|50.900|12.800
09235|Burkhardtsdorf|50.733|12.917
09236|Claußnitz|50.933|12.883
09241|Mühlau|50.900|12.767
09243|Niederfrohna|50.900|12.717
09244|Lichtenau|50.908|12.992
09247|Röhrsdorf|50.862|12.834
09249|Taura|50.917|12.850
09306|Königsfeld|51.033|12.817
09322|Penig|50.933|12.704
09326|Geringswalde|51.077|12.907
09328|Lunzenau|50.963|12.756
09337|Bernsdorf|50.801|12.667
09350|Lichtenstein/Sachsen|50.744|12.645
09353|Oberlungwitz|50.782|12.708
09355|Gersdorf|50.750|12.717
09356|Sankt Egidien|50.786|12.624
09366|Stollberg/Erzgebirge|50.715|12.775
09376|Oelsnitz/Erzgebirge|50.717|12.722
09380|Thalheim / Erzgebirge|50.700|12.850
09385|Lugau/Erzgebirge|50.750|12.758
09387|Jahnsdorf/Erzgebirge|50.750|12.850
09390|Gornsdorf|50.700|12.883
09392|Auerbach|50.683|12.917
09394|Hohndorf|50.740|12.681
09395|Hormersdorf|50.674|12.882
09399|Niederwürschnitz|50.725|12.750
09405|Zschopau|50.757|13.047
09419|Thum|50.671|12.951
09423|Gelenau/Erzgebirge|50.706|12.969
09427|Ehrenfriedersdorf|50.649|12.970
09429|Wolkenstein|50.656|13.071
09430|Drebach|50.688|13.017
09432|Großolbersdorf|50.700|13.083
09435|Scharfenstein|50.704|13.056
09437|Börnichen/Erzgebirge|50.758|13.125
09439|Amtsberg|50.750|13.006
09450|Erzgebirgssparkasse|50.578|13.005
09453|Landratsamt Erzgebirgskreis|50.587|13.009
09454|Agentur für Arbeit Annaberg-Buchholz|50.587|13.010
09456|Annaberg-Buchholz|50.583|13.039
09465|Sehmatal|50.517|12.983
09468|Tannenberg|50.617|12.929
09471|Bärenstein|50.525|13.042
09474|Crottendorf|50.517|12.950
09477|Jöhstadt|50.512|13.095
09481|Scheibenberg|50.558|12.890
09484|Oberwiesenthal|50.417|12.983
09487|Schlettau|50.559|12.953
09488|Wiesa|50.611|13.014
09496|Marienberg|50.627|13.203
09509|Pockau|50.724|13.280
09514|Lengefeld|50.719|13.193
09517|Zöblitz|50.659|13.230
09518|Großrückerswalde|50.633|13.117
09526|Heidersdorf|50.683|13.350
09544|Neuhausen/Erzgebirge|50.675|13.467
09548|Seiffen/Erzgebirge|50.633|13.458
09557|Flöha|50.856|13.074
09569|Falkenau|50.858|13.190
09573|Leubsdorf|50.806|13.134
09575|Eppendorf|50.800|13.233
09577|Niederwiesa|50.867|13.017
09579|Borstendorf|50.770|13.166
09595|Agentur für Arbeit Freiberg|50.911|13.342
09596|GAF Gesellschaft für Automatisierungstechnik mbH|50.917|13.348
09599|Freiberg|50.911|13.339
09600|Oberschöna|50.898|13.417
09603|Großschirma|50.966|13.286
09618|Brand-Erbisdorf|50.806|13.324
09619|Sayda|50.767|13.422
09623|Frauenstein|50.770|13.536
09627|Hilbersdorf|50.905|13.421
09629|Reinsberg|51.008|13.365
09633|Halsbrücke|50.950|13.350
09634|Siebenlehn|51.031|13.308
09638|Lichtenberg/Erzgebirge|50.833|13.417
09648|Kriebstein|50.986|12.975
09660|Agentur für Arbeit Hainichen|50.970|13.119
09661|Rossau|50.981|13.095
09669|Frankenberg/Sachsen|50.926|13.060
10026|N26 AG|52.517|13.415
10082|Deutsche Post AG RBZ Berlin EPOS-FI|52.532|13.384
10083|Deutsche Post AG Regionales Buchhaltungszentrum|52.532|13.384
10086|Job-Center Berlin Mitte|52.511|13.402
10096|Berliner Verkehrsbetriebe (BVG) Anstalt des öffentlichen Rechts|52.514|13.423
10098|Uni Klinikum Charite Medizinische Fakultät der Humboldt-Universität|52.524|13.380
10099|Humboldt-Universität|52.518|13.394
10102|Staatsbibliothek zu Berlin Preußischer Kulturbesitz|52.517|13.392
10103|TOTAL Deutschland GmbH|52.529|13.369
10104|Germany Trade & Invest Gesellschaft für Außenwirtschaft|52.511|13.390
10105|ABN AMRO Bank (D) AG|52.518|13.387
10106|Konzerthaus Berlin - Schauspielhaus am Gendarmenmarkt - Berliner Sinfonie-|52.513|13.398
10107|Elbo-Bau AG|52.511|13.385
10108|Jan Internationalo GmbH|52.525|13.384
10109|Deutsche Aussenhandelsbank AG|52.517|13.391
10112|ver.di Bundesverwaltung|52.509|13.428
10115|Berlin|52.532|13.385
10117|Berlin|52.517|13.387
10119|Berlin|52.531|13.405
10150|Berliner Feuerwehr|52.517|13.415
10169|Deutscher Mieterbund e.V.|52.518|13.414
10173|Alex-Hausverwaltung GmbH|52.526|13.414
10178|Berlin|52.521|13.410
10179|Berlin|52.512|13.416
10243|Berlin Friedrichshain|52.512|13.439
10245|Berlin Friedrichshain|52.501|13.465
10247|Berlin Friedrichshain|52.516|13.466
10249|Berlin Friedrichshain|52.524|13.443
10306|Amt für Statistik Berlin-Brandenburg|52.509|13.525
10313|Fachhochschule für Technik und Wirtschaft Berlin|52.493|13.526
10315|Berlin|52.513|13.515
10317|Berlin|52.498|13.491
10318|Berlin|52.483|13.529
10319|Berlin|52.499|13.519
10356|Jobcenter Geschäftsstelle Lichtenberg|52.518|13.488
10358|Finanzamt Lichtenberg/Hohenschönhausen|52.509|13.525
10360|Bezirksamt Lichtenberg von Berlin|52.509|13.525
10361|BerlinerLuft Holding GmbH|52.525|13.489
10362|Finanzamt für Körperschaften II und IV|52.515|13.489
10365|Berlin|52.521|13.497
10367|Berlin|52.525|13.482
10369|Berlin|52.529|13.470
10400|HUSS-MEDIEN GmbH|52.535|13.428
10405|Berlin|52.535|13.426
10407|Berlin|52.534|13.449
10409|Berlin|52.544|13.441
10431|Berliner Gebäudereinigung GmbH|52.543|13.430
10435|Berlin|52.538|13.411
10437|Berlin|52.545|13.413
10439|Berlin|52.552|13.412
10546|VHV Vereinigte Hannoversche Versicherung a.G.|52.533|13.280
10547|AVM|52.523|13.345
10548|Siemens AG Unternehmensbereich KWU|52.528|13.326
10551|Berlin|52.531|13.337
10553|Berlin|52.531|13.322
10555|Berlin|52.522|13.335
10557|Berlin|52.523|13.359
10559|Berlin|52.530|13.350
10585|Berlin|52.515|13.306
10587|Berlin|52.518|13.319
10589|Berlin|52.528|13.306
10617|R+V Versicherung|52.511|13.322
10623|Berlin|52.509|13.327
10625|Berlin|52.510|13.315
10627|Berlin|52.508|13.303
10629|Berlin|52.503|13.309
10702|Bundesarchiv|52.490|13.320
10703|NÜRNBERGER Lebensversicherung AG|52.502|13.321
10704|Deutsche Rentenversicherung Bund|52.490|13.311
10705|ZBI GmbH|52.497|13.293
10707|Berlin|52.497|13.314
10709|Berlin|52.494|13.303
10711|Berlin|52.498|13.290
10713|Berlin|52.485|13.313
10715|Berlin|52.482|13.329
10717|Berlin|52.491|13.328
10719|Berlin|52.499|13.326
10768|Volksfürsorge Schadenzentrum|52.500|13.325
10772|DIN Deutsches Institut für Normung e.V.|52.505|13.356
10773|Berlin Hyp Berlin-Hannoversche Hypothekenbank AG|52.507|13.346
10774|Linklaters LLP Rechtsanwälte Notare Steuerberater|52.510|13.376
10777|Berlin|52.498|13.343
10779|Berlin|52.492|13.339
10781|Berlin|52.494|13.353
10783|Berlin|52.496|13.362
10785|Berlin|52.507|13.364
10787|Berlin|52.508|13.344
10789|Berlin|52.502|13.338
10819|Deutschlandradio Kultur|52.481|13.338
10820|Bezirksamt Tempelhof-Schöneberg|52.484|13.345
10823|Berlin|52.487|13.351
10825|Berlin|52.484|13.341
10827|Berlin|52.484|13.354
10829|Berlin|52.476|13.361
10842|Allianz Baufinanzierung|52.434|13.536
10850|Allianz Lebensversicherungs-AG|52.434|13.536
10858|Mercedes-Benz Werk Berlin Ludwigsfelde GmbH|52.317|13.265
10859|Agentur für Arbeit Berlin Mitte|52.506|13.392
10860|Amtsgericht Tempelhof-Kreuzberg -Familiengericht-|52.499|13.382
10861|Amtsgericht Schöneberg|52.489|13.348
10862|Amtsgericht Charlottenburg|52.506|13.295
10863|Staatsanwaltschaft Berlin|52.518|13.357
10864|Berliner Wasserbetriebe Anstalt des Öffentlichen Rechts|52.516|13.411
10865|FuB|52.517|13.391
10867|Axel Springer SE|52.508|13.398
10868|Zentrale Zulagenstelle für Altersvermögen der BfA|52.492|13.310
10871|Stromnetz Berlin GmbH|52.496|13.455
10872|Toll Collect GmbH Fachbereich Kontrolle|52.507|13.375
10873|Centralvereinigung Deutscher Wirtschafts verbände für Handelsvermittlung (CDH)|52.522|13.389
10874|Friedrich-Ebert-Stiftung e.V.|52.510|13.374
10875|GVG Daimler AG & Co. Epsilon OHG|52.506|13.373
10876|Zweite Hand Verlagsgesellschaft mbH|52.505|13.381
10877|Commerzbank AG|52.512|13.433
10878|Daimler AG Mercedes Benz Vertriebsorganisation Deutschland|52.507|13.438
10880|DB Mobility Logistics AG Service Center Personal, Fachcenter Fahrvergünstigung|52.533|13.384
10881|Deutsche Post AG Niederlassung BRIEF Berlin Zentrum|52.467|13.373
10882|TÜV Rheinland Group|52.464|13.370
10883|Konsul Inkasso GmbH|52.513|13.319
10884|Sparda Bank Berlin|52.521|13.493
10885|TeleColumbus Gruppe Logistikzentrum|52.526|13.322
10886|Lloyds Bank GmbH|52.520|13.404
10887|ZDF Hauptstadtstudio Berlin|52.517|13.387
10888|Axel Springer SE|52.508|13.398
10889|Landesbank Berlin|52.521|13.414
10890|Deutsche Bank AG|52.512|13.389
10891|Commerzbank AG|52.512|13.433
10892|Berliner Volksbank eG|52.578|13.294
10893|Weberbank Actiengesellschaft|52.483|13.293
10896|UniCredit Bank AG|52.512|13.315
10898|Sanofi-Synthelabo Beteiligungs GmbH|52.509|13.372
10899|BASF Services Europe GmbH|52.504|13.451
10901|Daimler AG, NL Berlin|52.515|13.329
10902|Walter De Gruyter Verlag & Co.|52.505|13.360
10903|DKV AG|52.507|13.379
10904|Deutsche Post AG Nachbuchung Post Service|52.495|13.484
10905|Deutsche Post AG SNL Filialen Sachgebiet Fulfilment Clearingstelle|52.467|13.373
10907|Konrad-Adenauer-Stiftung|52.509|13.352
10908|DKB AG - DKB Service GmbH|52.407|13.054
10909|DKB AG - DKB Service GmbH|52.407|13.054
10910|norisbank GmbH|50.719|7.117
10912|Feuersozietät Berlin Brandenburg Versicherung AG|52.505|13.369
10913|Feuersozietät Berlin Brandenburg Versicherung AG|52.505|13.369
10914|HUK-Coburg|52.502|13.336
10916|Postbank Niederlassung Berlin|52.523|13.348
10917|Bundesdruckerei GmbH|52.508|13.403
10918|Bundesdruckerei GmbH|52.508|13.403
10919|Deutsche Kreditbank AG|52.511|13.388
10934|Berliner Wochenblatt Verlag GmbH|52.501|13.388
10956|Agentur f. Arbeit Berlin Mitte|52.506|13.392
10958|Bundesdruckerei GmbH|52.499|13.392
10959|Amtsgericht Tempelhof-Kreuzberg -Familiengericht-|52.499|13.382
10961|Berlin Kreuzberg|52.493|13.398
10963|Berlin Kreuzberg|52.500|13.381
10965|Berlin Kreuzberg|52.486|13.395
10967|Berlin Kreuzberg|52.490|13.416
10969|Berlin Kreuzberg|52.502|13.401
10997|Berlin Kreuzberg|52.501|13.436
10999|Berlin Kreuzberg|52.497|13.427
11010|Bundespräsidialamt|52.516|13.353
11011|Berlin|52.518|13.376
11013|Auswärtiges Amt|52.515|13.399
11014|Bundesministerium des Innern und für Heimat|52.523|13.362
11017|Bundesministerium für Arbeit und Soziales|52.512|13.384
11052|Deutscher Industrie und Handelskammertag DIHK|52.515|13.405
11053|Industrie-Initiative für Umweltschutz e.V.|52.515|13.405
11054|Bundesvereinigung der Deutschen Arbeitgeberverbände|52.515|13.405
11055|Bundesministerium für Gesundheit|52.542|13.414
11056|Vertretung des Landes Niedersachsen beim Bund Büro Berlin|52.512|13.379
11501|Zalando SE|52.505|13.447
11503|Deutsche Post AG Finance & HR Operations Deutschland|52.495|13.484
11504|Deutsche Post AG Service Center National SG 1216 Abrechnung Pressepost|52.495|13.484
11505|Deutsche Post AG NL Paket Berlin|52.467|13.372
11506|GEMA - Bezirksdirektion|52.504|13.346
11507|uni-assist e.V.|52.472|13.366
11508|Deutsche Post AG Sonderstempelstelle|52.467|13.373
11509|Berliner Verlag GmbH|52.508|13.404
11510|Universal Music Entertainment GmbH|52.507|13.438
11511|Vattenfall GmbH|52.477|13.364
11512|Versorgungswerk der Presse GmbH|48.771|9.179
11513|Bundesamt für die Sicherheit der nuklearen Entsorgung|52.515|13.335
11515|Allianz Versicherungs - AG Zweigniederlassung Berlin|52.434|13.536
11516|AMN Data Solutions GmbH|52.502|13.407
12028|Jobcenter Neukölln|52.479|13.428
12032|Senatsverwaltung für Finanzen Steuerabteilung|52.515|13.412
12037|Finanzamt Neukölln Nord|52.474|13.457
12038|Amtsgericht Neukölln|52.482|13.434
12039|Agentur für Arbeit Berlin Süd|52.470|13.465
12040|Bezirksamt Neukölln|52.481|13.435
12043|Berlin|52.480|13.437
12045|Berlin|52.486|13.439
12047|Berlin|52.490|13.428
12049|Berlin|52.476|13.422
12051|Berlin|52.467|13.430
12053|Berlin|52.477|13.432
12055|Berlin|52.471|13.449
12057|Berlin|52.468|13.463
12059|Berlin|52.481|13.451
12095|Deutsche Postbank AG Belegarchiv Berlin|52.401|13.382
12096|Der Polizeipräsident in Berlin|52.456|13.387
12099|Berlin|52.464|13.402
12101|Berlin|52.478|13.379
12103|Berlin|52.464|13.375
12105|Berlin|52.449|13.371
12107|Berlin|52.431|13.392
12109|Berlin|52.447|13.399
12154|Galeria Karstadt Kaufhof GmbH|52.462|13.325
12157|Berlin|52.465|13.346
12159|Berlin|52.474|13.337
12161|Berlin|52.470|13.327
12163|Berlin|52.463|13.319
12165|Berlin|52.456|13.315
12167|Berlin|52.449|13.334
12169|Berlin|52.455|13.344
12200|FU Berlin Fachbereich Humanmedizin Universitätsklinikum Benjamin Franklin|52.432|13.307
12203|Berlin|52.444|13.310
12205|Berlin|52.434|13.294
12207|Berlin|52.420|13.313
12209|Berlin|52.418|13.329
12247|Berlin|52.440|13.346
12249|Berlin|52.426|13.352
12274|Dr. Kade Pharmazeutische Fabrik GmbH|52.412|13.383
12277|Berlin|52.413|13.375
12279|Berlin|52.411|13.353
12305|Berlin|52.403|13.402
12307|Berlin|52.389|13.391
12309|Berlin|52.391|13.417
12345|Krankenhaus Neukölln|52.445|13.436
12347|Berlin|52.451|13.428
12349|Berlin|52.425|13.422
12351|Berlin|52.433|13.456
12353|Berlin|52.423|13.459
12355|Berlin|52.411|13.498
12357|Berlin|52.429|13.491
12359|Berlin|52.447|13.453
12435|Berlin|52.487|13.467
12437|Berlin|52.462|13.482
12439|Berlin|52.449|13.527
12459|Berlin|52.466|13.528
12485|Berlin-Chemie-AG|52.434|13.557
12487|Berlin|52.444|13.505
12489|Berlin|52.436|13.543
12521|Flughafen Berlin Brandenburg GmbH|52.390|13.518
12524|Berlin|52.413|13.542
12526|Berlin|52.398|13.564
12527|Berlin|52.386|13.634
12529|Schönefeld|52.389|13.504
12552|DRK Kliniken Köpenick|52.445|13.594
12555|Berlin|52.463|13.579
12557|Berlin|52.430|13.592
12559|Berlin|52.415|13.663
12587|Berlin|52.459|13.636
12589|Berlin|52.444|13.703
12616|Agentur für Arbeit Berlin Mitte Gst. Mahrzahn-Hellersdorf|52.514|13.607
12619|Berlin|52.523|13.588
12621|Berlin|52.503|13.588
12623|Berlin|52.503|13.617
12627|Berlin|52.537|13.614
12629|Berlin|52.541|13.590
12670|Deutsche Versicherungs - AG KD Berlin|52.553|13.543
12671|Bezirksamt Marzahn von Berlin|52.528|13.540
12677|Gewerbekomplex|52.555|13.550
12678|Banc Tec GmbH|49.997|8.656
12679|Berlin|52.550|13.566
12681|Berlin|52.537|13.537
12683|Berlin|52.508|13.559
12685|Berlin|52.539|13.565
12687|Berlin|52.556|13.565
12689|Berlin|52.566|13.568
12712|Deutsche Post AG Niederlassung BRIEF Berlin Südost|52.386|13.489
13047|Reinickendorf|52.545|13.485
13048|imbau Berlin GmbH|52.546|13.501
13051|Berlin|52.581|13.491
13053|Berlin|52.550|13.505
13055|Berlin|52.540|13.496
13057|Berlin|52.571|13.541
13059|Berlin|52.581|13.522
13086|Berlin|52.556|13.448
13088|Berlin|52.560|13.471
13089|Berlin|52.571|13.441
13122|MDC Max-Delbrück-Centrum für molekulare Medizin|52.629|13.506
13125|Berlin|52.633|13.483
13127|Berlin|52.620|13.438
13129|Berlin|52.592|13.458
13156|Berlin|52.582|13.400
13158|Berlin|52.593|13.383
13159|Berlin|52.623|13.398
13187|Berlin|52.569|13.408
13189|Berlin|52.564|13.422
13340|Frölich & Kaufmann Verlag und Versand GmbH|52.558|13.372
13341|Bezirksamt Mitte von Berlin|52.527|13.338
13342|Bayer Pharma AG|52.542|13.367
13343|Zentrales Mahngericht|52.550|13.375
13344|Pharma Verlagsbuchhandlung GmbH|52.542|13.353
13347|Berlin|52.549|13.366
13349|Berlin|52.558|13.347
13351|Berlin|52.551|13.333
13353|Berlin|52.542|13.350
13355|Berlin|52.542|13.390
13357|Berlin|52.550|13.383
13359|Berlin|52.560|13.385
13400|Bundesarchiv|52.586|13.323
13403|Berlin|52.574|13.322
13405|Berlin|52.560|13.297
13407|Berlin|52.573|13.351
13409|Berlin|52.568|13.371
13435|Berlin|52.602|13.346
13437|Berlin|52.590|13.328
13439|Berlin|52.598|13.358
13465|Berlin|52.640|13.290
13467|Berlin|52.617|13.307
13469|Berlin|52.612|13.342
13496|Deutsche Post AG NL Rentenservice Berlin|52.578|13.294
13497|Deutsche Post AG NL Rentenservice Berlin|52.578|13.294
13498|lekker Energie GmbH|52.532|13.390
13499|Deutsche Telekom AG Group Supply Services|52.576|13.295
13500|Deutsche Babcock Borsig AG|52.583|13.285
13503|Berlin|52.612|13.249
13505|Berlin|52.584|13.240
13507|Berlin|52.577|13.272
13509|Berlin|52.589|13.301
13565|KBA-Berlin GmbH|52.564|13.220
13578|Hertie GmbH|52.534|13.189
13581|Berlin|52.531|13.179
13583|Berlin|52.544|13.182
13585|Berlin|52.548|13.205
13587|Berlin|52.577|13.185
13589|Berlin|52.557|13.168
13591|Berlin|52.535|13.140
13593|Berlin|52.515|13.167
13595|Berlin|52.512|13.196
13597|Berlin|52.527|13.220
13599|Berlin|52.546|13.235
13619|Mail Box Direkt-Marketing Service GmbH|52.539|13.218
13622|Siemens AG|52.535|13.274
13623|Siemens AG|52.538|13.262
13624|Siemens AG GSS HR PS PSG FS|52.538|13.262
13625|Osram GmbH|52.542|13.284
13627|Berlin|52.540|13.299
13629|Berlin|52.542|13.266
13660|Deutsche Post AG Niederlassung BRIEF Berlin Nord|52.620|13.208
14045|Agentur für Arbeit Berlin Nord|52.516|13.280
14046|Rundfunk Berlin-Brandenburg|52.507|13.278
14047|Deutsche Rentenversicherung Berlin|52.513|13.282
14050|Berlin|52.521|13.268
14052|Berlin|52.516|13.257
14053|Berlin|52.516|13.239
14055|Berlin|52.509|13.244
14057|Berlin|52.507|13.288
14059|Berlin|52.520|13.288
14089|Berlin|52.471|13.152
14107|Helmholtz-Zentrum Berlin für Materialien und Energie GmbH|52.411|13.130
14109|Berlin|52.420|13.144
14129|Berlin|52.446|13.203
14131|Berlin|52.517|13.400
14160|Ford Werke AG|52.421|13.266
14163|Berlin|52.437|13.239
14165|Berlin|52.417|13.254
14167|Berlin|52.421|13.277
14169|Berlin|52.450|13.257
14191|Rat für Sozial- und Wirtschaftsdaten|52.459|13.304
14193|Berlin|52.483|13.236
14195|Berlin|52.459|13.283
14197|Berlin|52.473|13.312
14199|Berlin|52.478|13.295
14322|AOK Nordost Die Gesundheitskasse|52.401|13.252
14328|Cornelsen Verlag GmbH & Co.|52.474|13.302
14329|Verti früher Direct Line Versicherung AG|52.400|13.247
14424|Max-Planck-Institut|52.415|12.969
14425|BASE c/o E-Plus Service GmbH & Co.KG|52.392|13.083
14456|AOK Nordost Die Gesundheitskasse|52.401|13.252
14457|Deutsche Post AG Direkt Marketing Center Potsdam|52.507|13.379
14458|Ostdeutsche Sparkassenakademie|52.375|13.014
14459|Mittelbrandenburgische Sparkasse in Potsdam|52.362|13.095
14461|Potsdam|52.403|13.062
14462|Agentur für Arbeit Potsdam|52.380|13.087
14463|LBS Landesbausparkasse NordOst AG|52.375|13.014
14464|Zalando Lounge|52.377|13.306
14465|Familienkasse Berlin-Brandenburg|52.388|13.078
14467|Potsdam|52.403|13.063
14469|Potsdam|52.409|12.990
14471|Potsdam|52.374|13.010
14473|Potsdam|52.391|13.065
14476|Marquardt|52.468|12.990
14478|Potsdam|52.373|13.091
14480|Potsdam|52.369|13.127
14482|Potsdam|52.387|13.099
14510|AOK für das Land Brandenburg|52.401|13.244
14513|Teltow|52.403|13.260
14532|Philippsthal|52.334|13.165
14542|Werder (Havel)|52.339|12.919
14547|Stücken|52.242|13.025
14548|Schwielowsee|52.339|12.972
14550|Krielow|52.410|12.798
14552|Tremsdorf|52.283|13.075
14554|Seddiner See|52.272|13.017
14557|Wilhelmshorst|52.324|13.064
14558|Bergholz-Rehbrücke|52.347|13.105
14612|Falkensee|52.560|13.093
14621|Schönwalde|52.619|13.127
14624|Dallgow-Döberitz|52.543|13.058
14627|Elstal|52.542|12.988
14641|Tremmen|52.625|12.854
14655|MyBrands Zalando eLogistics GmbH & Co.KG|52.604|12.975
14656|Brieselang|52.583|13.000
14662|Warsow|52.720|12.618
14669|Ketzin|52.481|12.815
14710|Landkreis Havelland Haupt und Personalamt|52.605|12.349
14712|Rathenow|52.607|12.337
14715|Gräningen|52.583|12.450
14727|Premnitz|52.527|12.358
14728|Rhinow|52.731|12.371
14765|Landesjustizkasse bei dem Brandenburgischen Oberlandesgericht|52.412|12.541
14767|ZF Brandenburg GmbH|52.411|12.544
14770|Brandenburg an der Havel|52.419|12.523
14772|Brandenburg an der Havel|52.436|12.530
14774|Brandenburg an der Havel|52.386|12.414
14776|Brandenburg an der Havel|52.404|12.568
14778|Gollwitz|52.390|12.645
14789|Rosenau|52.367|12.358
14793|Gräben|52.233|12.350
14797|Kloster Lehnin|52.327|12.662
14798|Havelsee|52.493|12.467
14806|Planetal|52.136|12.614
14822|Borkwalde|52.207|12.788
14823|Niemegk|52.053|12.631
14827|Wiesenburg|52.115|12.455
14828|Görzke|52.172|12.375
14913|Herbersdorf|51.933|13.295
14929|Treuenbrietzen|52.097|12.873
14943|Lühsdorf|52.156|13.168
14947|Nuthe-Urstromtal|52.112|13.215
14959|Schönhagen|52.215|13.186
14974|Thyrow|52.278|13.247
14979|Großbeeren|52.359|13.310
14980|Zalando Lounge|52.377|13.306
15220|Agentur für Arbeit Frankfurt (Oder)|52.330|14.533
15224|ARGUS DATA INSIGHTS Service GmbH|52.291|14.470
15227|Bundesverwaltungsamt|52.559|13.441
15228|Deutsche Rentenversicherung Berlin-Brandenburg|52.311|14.486
15229|Märkisches Medienhaus GmbH & Co. KG|52.339|14.547
15230|Frankfurt (Oder)|52.347|14.554
15232|Frankfurt (Oder)|52.324|14.533
15234|Frankfurt (Oder)|52.365|14.524
15236|Jacobsdorf Jacobsdorf|52.350|14.400
15295|Ziltendorf|52.233|14.582
15299|Mixdorf|52.150|14.408
15306|Lindendorf Dolgelin|52.506|14.356
15320|Neuhardenberg|52.643|14.239
15324|Gieshof-Zelliner Loose|52.700|14.356
15326|Fichtenhöhe Carzig|52.426|14.473
15328|Alt Tucheband|52.568|14.536
15344|Strausberg|52.579|13.887
15345|Prötzel|52.555|13.962
15366|Dahlwitz-Hoppegarten|52.540|13.675
15370|Petershagen-Eggersdorf|52.513|13.767
15372|Müncheberg|52.500|14.133
15374|Müncheberg|52.511|14.136
15377|Oberbarnim Grunow|52.601|14.073
15378|Herzfelde|52.495|13.852
15515|Finanzamt|52.366|14.059
15517|Fürstenwalde/Spree|52.383|14.050
15518|Grünheide (Mark)|52.394|14.167
15526|Reichenwalde|52.283|14.067
15528|Grünheide (Mark) Spreeau|52.367|13.886
15537|Gosen Neu Zittau|52.417|13.817
15559|Dienstleistungszentrum der Cemex|52.486|13.825
15562|Rüdersdorf bei Berlin|52.471|13.774
15566|Schöneiche bei Berlin|52.460|13.705
15569|Woltersdorf|52.446|13.756
15711|Schenkendorf|52.279|13.633
15712|Zernsdorf|52.297|13.700
15713|Niederlehme|52.343|13.677
15732|Schulzendorf|52.362|13.598
15738|Zeuthen|52.348|13.622
15741|Motzen|52.232|13.648
15745|Wildau|52.317|13.633
15746|Groß Köris|52.166|13.659
15748|Münchehofe|52.128|13.800
15749|Ragow|52.302|13.544
15752|Kolberg|52.224|13.805
15754|Gussow|52.267|13.769
15755|Töpchin|52.150|13.620
15757|Oderin|52.075|13.700
15806|Zossen|52.219|13.417
15827|Blankenfelde|52.329|13.426
15831|Groß Kienitz|52.360|13.463
15834|Rangsdorf|52.291|13.419
15837|Baruth/Mark|52.050|13.500
15838|Kummersdorf-Gut|52.148|13.391
15848|Beeskow Bornow|52.150|14.217
15859|Rieplos|52.233|13.896
15864|Rietz-Neuendorf Glienicke|52.224|14.067
15868|Lieberose|52.018|14.361
15887|Medent GmbH|52.165|14.606
15888|EKO - Stahl AG|52.162|14.628
15890|Schlaubetal Bremsdorf|52.150|14.533
15898|Neuzelle Bomsdorf|52.067|14.642
15907|Lübben (Spreewald)|51.946|13.885
15910|Schlepzig|52.059|13.949
15913|Lamsfeld-Groß Liebitz|51.974|14.085
15926|Bersteland Reichwalde|51.821|13.694
15936|Steinreich|51.924|13.469
15938|Drahnsdorf|51.950|13.583
16222|Agentur für Arbeit Eberswalde|52.836|13.808
16225|Eberswalde|52.834|13.822
16227|Eberswalde|52.833|13.833
16230|Sydower Fließ|52.776|13.811
16244|Altenhof|52.887|13.736
16247|Althüttendorf|52.975|13.807
16248|Lunow-Stolzenhagen|52.870|14.023
16259|Schiffmühle|52.765|14.018
16269|Bliesdorf Bliesdorf|52.697|14.154
16278|Mark Landin|53.053|13.999
16303|Schwedt/Oder|53.066|14.271
16306|Zichow|53.184|14.209
16307|Schönfeld|53.272|14.379
16321|Lindenberg|52.682|13.597
16341|Zepernick|52.638|13.543
16348|Prenden|52.810|13.522
16352|Schönerlinde|52.678|13.440
16356|Seefeld|52.628|13.683
16359|Biesenthal|52.764|13.605
16515|Neuholland|52.789|13.309
16540|Stolpe|52.669|13.269
16547|Birkenwerder|52.683|13.283
16548|Glienicke/Nordbahn|52.635|13.307
16552|Schildow|52.636|13.376
16556|Borgsdorf|52.713|13.277
16559|Liebenthal|52.876|13.431
16562|Bergfelde|52.673|13.319
16565|Lehnitz|52.740|13.263
16567|Mühlenbeck|52.660|13.358
16727|Velten|52.637|13.246
16759|B.R.A.H.M.S. Diagnostica GmbH|52.633|13.210
16761|Hennigsdorf|52.636|13.204
16766|Oberkrämer|52.673|13.171
16767|Leegebruch|52.737|13.182
16775|Schönermark|53.028|13.252
16792|Kurtschlag|52.983|13.380
16798|Himmelpfort|53.186|13.171
16814|Agentur für Arbeit Neuruppin|52.889|12.810
16816|Neuruppin|52.928|12.803
16818|Basdorf|52.929|12.733
16827|Alt Ruppin|52.948|12.848
16831|Rheinsberg Heinrichsdorf|53.100|12.899
16833|Fehrbellin Tarmow|52.782|12.774
16835|Rheinsberg Dierberg|52.937|12.992
16837|Rheinsberg Flecken Zechlin|53.142|12.767
16845|Märkisch Linden|52.857|12.449
16866|Kyritz Drewen|52.983|12.250
16868|Wusterhausen (Dosse)|52.883|12.467
16909|Wittstock/Dosse Dossow|53.150|12.467
16918|Wittstock/Dosse Freyenstein|53.283|12.350
16921|Alt Krüssow|53.150|12.267
16928|Lindenberg|53.118|12.184
16945|Meyenburg|53.278|12.200
16949|Putlitz|53.233|12.071
17030|Deutsche Rentenversicherung|53.519|13.258
17033|Neubrandenburg|53.548|13.255
17034|Neubrandenburg|53.576|13.280
17036|Neubrandenburg|53.554|13.297
17039|Wulkenzin|53.607|13.337
17049|Deutsche Post AG Niederlassung BRIEF Neubrandenburg|53.575|13.213
17050|Agentur für Arbeit Neubrandenburg|53.569|13.268
17087|Altentreptow|53.694|13.265
17089|Gültz|53.762|13.313
17091|Rosenow|53.666|13.104
17094|Cölpin|53.476|13.334
17098|Friedland|53.670|13.554
17099|Schwanbeck|53.618|13.482
17109|Demmin|53.908|13.031
17111|Siedenbrünzow|53.855|13.021
17121|Loitz|53.985|13.166
17126|Jarmen|53.924|13.340
17129|Kruckow|53.877|13.261
17139|Basedow|53.701|12.755
17153|Ivenack|53.661|12.905
17154|Neukalen|53.823|12.790
17159|Dargun|53.902|12.850
17166|Groß Roge|53.751|12.575
17168|Matgendorf|53.868|12.573
17179|Walkendorf|53.960|12.688
17192|Kargow|53.546|12.783
17194|Hinrichshagen|53.613|12.559
17207|Bollewick|53.382|12.584
17209|Wredenhagen|53.346|12.475
17213|Malchow|53.447|12.425
17214|Silz|53.520|12.424
17217|Mallin|53.520|13.084
17219|Ankershagen|53.525|12.979
17235|Neustrelitz|53.361|13.073
17237|Grünow|53.390|13.177
17240|Zalando SE|52.505|13.447
17248|Rechlin|53.314|12.736
17252|Mirow|53.250|12.825
17255|Wesenberg|53.228|12.970
17258|Feldberger Seenlandschaft|53.339|13.419
17259|Feldberger Seenlandschaft|53.339|13.419
17268|Röddelin|53.120|13.554
17279|Lychen|53.212|13.315
17291|Grünow|53.316|13.950
17305|bon prix Handelsgesellschaft mbH|53.508|14.022
17306|prix chic Handelsgesellschaft mbH|53.508|14.022
17308|Rainbow Handelsgesellschaft mbH|53.508|14.022
17309|Brietzig|53.500|13.990
17321|Glashütte|53.459|14.229
17322|Lebehn|53.474|14.290
17326|Brüssow|53.400|14.125
17328|Wollin|53.306|14.227
17329|Nadrensee|53.338|14.307
17335|Strasburg|53.510|13.745
17337|Uckerland|53.544|13.806
17348|Woldegk|53.480|13.549
17349|Lindetal|53.536|13.572
17358|Torgelow-Holländerei|53.634|14.014
17367|Eggesin|53.680|14.080
17373|Ueckermünde|53.738|14.045
17375|Altwarp|53.726|14.094
17379|Wietstock|53.661|13.836
17389|Anklam|53.856|13.690
17390|Murchin|53.916|13.654
17391|Iven|53.839|13.449
17392|Neuenkirchen|53.769|13.594
17398|Bargischow|53.767|13.754
17406|Morgenitz|53.900|13.949
17419|Korswandt|53.889|14.165
17424|Heringsdorf|53.950|14.167
17429|Bansin|53.941|14.067
17438|Wolgast|54.053|13.772
17440|Buggenhagen|54.011|13.785
17449|Mölschow|54.098|13.832
17454|Zinnowitz|54.067|13.900
17459|Zempin|54.037|14.005
17474|Agentur für Arbeit|54.074|13.384
17475|Universitätsklinikum der E.-M.-A.-UNI Anstalt des öffentlichen Rechts|54.093|13.399
17489|Greifswald|54.088|13.388
17491|Greifswald|54.083|13.406
17493|Greifswald|54.090|13.446
17495|Züssow|53.993|13.571
17498|Dersekow|54.053|13.351
17506|Kölzin|53.948|13.409
17509|Lubmin|54.099|13.610
18048|Agentur für Arbeit Rostock|54.087|12.085
18050|Hansestadt Rostock -Stadtverwaltung-|54.089|12.141
18051|Universität Rostock|54.087|12.136
18052|HUK-Coburg|54.091|12.116
18053|Deutsche Telekom AG T-Com ACTK, PATK, BBA|54.092|12.113
18055|Rostock|54.087|12.154
18057|Rostock|54.087|12.106
18059|Papendorf|54.026|12.109
18060|Deutsche Post AG HR Service Germany|54.079|12.220
18069|Rostock|54.105|12.043
18101|Deutsche Post AG Niederlassung Rostock|54.079|12.220
18106|Rostock|54.083|12.133
18107|Rostock|54.151|12.025
18109|Rostock|54.147|12.069
18119|Rostock|54.083|12.133
18146|Rostock|54.128|12.176
18147|Rostock|54.124|12.124
18181|Seeheilbad Graal-Müritz|54.251|12.251
18182|Gelbensande|54.177|12.289
18184|Hohenfelde|54.111|12.300
18190|Sanitz|54.078|12.376
18195|Cammin|54.036|12.511
18196|Kavelstorf|54.012|12.205
18198|Stäbelow|54.047|12.038
18209|Wittenbeck|54.105|11.851
18211|Admannshagen-Bargeshagen|54.136|11.939
18225|Kühlungsborn|54.150|11.750
18230|Bastorf|54.097|11.699
18231|Neubukow|54.032|11.672
18233|Rakow|54.010|11.703
18236|Altenhagen|54.042|11.797
18239|Satow|54.007|11.925
18246|Zepelin|53.846|11.942
18249|Penzin|53.787|11.926
18258|Rukieten|53.941|12.102
18271|Amt Güstrow-Land|53.794|12.178
18273|Güstrow|53.797|12.173
18276|Gutow|53.769|12.138
18279|Langhagen|53.767|12.398
18292|Krakow am See|53.667|12.303
18299|Dolgen|53.911|12.338
18311|Ribnitz-Damgarten|54.242|12.457
18314|Bartelshagen II|54.304|12.683
18317|Saal|54.310|12.499
18320|Schlemmin|54.236|12.595
18334|Langsdorf|54.111|12.674
18337|Marlow|54.154|12.573
18347|Dierhagen|54.347|12.398
18356|Pruchten|54.364|12.674
18374|Zingst|54.436|12.689
18375|Born a. Darß|54.427|12.581
18431|Deutsche Rentenversicherung Bund|54.338|13.067
18432|Agentur für Arbeit Stralsund|54.308|13.069
18435|Stralsund|54.327|13.064
18437|Stralsund|54.304|13.046
18439|Stralsund|54.302|13.093
18442|Jakobsdorf|54.296|12.932
18445|Altenpleen|54.362|13.001
18461|Franzburg|54.197|12.882
18465|Drechow|54.140|12.757
18469|Velgast|54.287|12.801
18507|Grimmen|54.112|13.040
18510|Behnkendorf|54.192|13.077
18513|Glewitz|54.055|12.904
18516|Süderholz|54.076|13.133
18519|Horst|54.187|13.208
18528|Patzig|54.444|13.441
18546|Sassnitz|54.513|13.620
18551|Glowe|54.569|13.554
18556|Altenkirchen|54.631|13.343
18565|Insel Hiddensee|54.549|13.104
18569|Neuenkirchen|54.493|13.257
18573|Dreschvitz|54.355|13.249
18574|Garz|54.303|13.350
18581|Putbus|54.355|13.476
18586|Sellin|54.333|13.700
18609|Binz|54.383|13.617
19020|Agentur für Arbeit Schwerin|53.659|11.360
19048|Der Ministerpräsident des Landes M V Staatskanzlei|53.629|11.416
19049|Klinikum Schwerin|53.651|11.407
19050|Zeitungsverlag Schwerin GmbH & Co. KG|53.606|11.425
19051|Techniker Krankenkasse Servicezentrum Unfälle|53.631|11.410
19053|Schwerin|53.631|11.409
19055|Schwerin|53.644|11.410
19057|Schwerin|53.638|11.377
19059|Schwerin|53.641|11.390
19061|Schwerin|53.599|11.404
19063|Schwerin|53.601|11.443
19065|Raben Steinfeld|53.610|11.544
19067|Leezen|53.697|11.527
19069|Böken|53.711|11.356
19071|Dalberg-Wendelstorf|53.691|11.273
19073|Wittenförden|53.577|11.288
19075|Warsow|53.541|11.354
19077|Sülstorf|53.483|11.434
19079|Banzkow|53.525|11.523
19085|VSP Versand-Service Plate oHG|53.555|11.503
19086|Plate|53.551|11.509
19089|Zapel|53.573|11.681
19101|Deutsche Post AG Niederlassung BRIEF Schwerin|53.568|11.375
19205|Krembz|53.693|11.117
19209|Badow|53.623|11.176
19217|Nesow|53.765|10.986
19230|Picher|53.411|11.233
19243|Boddin|53.528|11.053
19246|Lüttow|53.540|10.952
19249|Jessenitz|53.309|11.086
19258|Gallin|53.407|10.799
19260|Vellahn|53.412|10.924
19273|Melkof|53.347|10.940
19288|Lüblow|53.330|11.405
19294|Karstädt|53.218|11.373
19300|Kremmin|53.269|11.649
19303|Heidhof|53.173|11.202
19306|Blievenstorf|53.379|11.666
19309|Besandten|53.086|11.461
19322|Wittenberge|53.005|11.794
19334|KMG Kliniken PLC|52.960|11.951
19336|Viesecke|52.976|12.003
19339|Netzow|52.914|12.139
19348|Perleberg|53.114|11.928
19357|Karstädt|53.173|11.673
19367|TicketOnline Sales & Service Center GmbH|53.428|11.831
19370|Parchim|53.426|11.849
19372|Rom|53.361|11.799
19374|Friedrichsruhe|53.515|11.772
19376|Siggelkow|53.335|11.934
19386|Gallin-Kuppentin|53.460|12.054
19395|Wendisch Priborn|53.431|12.232
19399|Diestelow|53.578|12.075
19406|Mustin|53.687|11.896
19412|Langen Jarchow|53.737|11.674
19417|Warin|53.788|11.642
20038|Hamburg|53.554|9.995
20066|AdvoCard Rechtschutzversicherung Aktiengesellschaft|53.601|10.027
20067|Yvonne Bauer Service KG|53.548|10.003
20068|GlaxoSmithKline GmbH & Co. KG Rechnungskontrolle|53.546|10.026
20069|Familienkasse Nord|53.552|10.018
20070|Agentur für Arbeit Hamburg|53.552|10.018
20071|Volksfürsorge AG Vertriebsgesellschaft für Vorsorge- und Finanzprodukte|53.601|10.027
20072|neue leben Lebensversicherung AG|53.545|10.026
20073|Vattenfall Europe AG|53.533|9.979
20074|Generali Versicherung|53.551|10.014
20076|AMB Generali Schadenmanagement GmbH|53.601|10.027
20077|Heinrich Bauer Verlagsgruppe|53.548|10.003
20079|Hamburg Commercial Bank AG|53.552|9.998
20080|DPV Deutscher Pressevertrieb|53.542|9.985
20081|AachenMünchener Versicherung AG|53.545|10.021
20083|Viridium Customer Service GmbH|48.105|11.639
20084|Volksfürsorge Deutsche Sachversicherung AG|53.601|10.027
20085|EOS DID Deutscher Inkasso-Dienst GmbH|53.556|10.017
20086|Bauer Vertriebs KG|53.548|10.003
20087|Neugebauer Service OHG|53.597|10.061
20088|Otto Versand|53.606|10.079
20090|HUK - Coburg|53.547|10.020
20091|Mobil Krankenkasse|53.549|10.009
20092|Commerzbank AG GS-BO Credit|53.559|10.022
20095|Hamburg|53.549|10.007
20097|Hamburg Hammerbrook|53.547|10.017
20099|Hamburg Sankt Georg|53.556|10.011
20139|KNSK, BBDO Werbeagentur GmbH, GWA|53.571|9.992
20140|GEZ|53.576|9.991
20144|Hamburg Harvestehude|53.574|9.981
20146|Hamburg|53.569|9.985
20148|Hamburg Rotherbaum|53.569|9.987
20149|Hamburg|53.576|9.987
20242|Verlagsgruppe Milchstraße|53.564|9.995
20243|Reifen Helm GmbH|53.585|9.970
20244|Seniorenzentrum St. Markus Hoheluft|53.590|9.974
20245|Beiersdorf AG|53.579|9.960
20246|Universitätsklinikum Hamburg-Eppendorf|53.590|9.979
20247|Wine Dock GmbH|53.559|9.909
20249|Hamburg Winterhude|53.589|9.987
20251|Hamburg|53.586|9.981
20253|Hamburg Eimsbüttel|53.581|9.970
20255|Hamburg|53.581|9.950
20257|Hamburg Eimsbüttel|53.572|9.945
20259|Hamburg|53.572|9.952
20346|EXXON Mobil Central Europe Holding GmbH|53.555|9.984
20347|Berufsgenossenschaft für Gesundheitsdienst und Wohlfahrtspflege|53.557|9.987
20348|Landgericht Hamburg|53.556|9.977
20350|COMPUTER BILD Axel Springer Computer BILD Digital GmbH|53.553|9.985
20351|SIGNAL IDUNA Gruppe|53.561|9.994
20354|Hamburg Rotherbaum|53.554|9.982
20355|Hamburg|53.551|9.979
20357|Hamburg Sankt Pauli|53.563|9.959
20359|Hamburg Altona-Altstadt|53.551|9.968
20444|Gruner + Jahr AG & CoKG|53.545|9.980
20445|FUNKE Medien Hamburg GmbH|53.549|9.990
20446|Körber-Stiftung|53.543|9.984
20449|Deutscher Ring Krankenversicherungsverein a.G|53.561|9.994
20450|Greenpeace e.V.|53.542|10.002
20451|ZEUS Vermittlungsgesellschaft mbH|53.574|10.015
20452|R+V Allgemeine Versicherung AG|53.548|9.985
20453|Statistisches Amt für Hamburg und Schleswig-Holstein|53.546|9.993
20454|Spiegel-Verlag Rudolf Augstein GmbH & Co. KG|53.546|10.004
20457|Hamburg Kleiner Grasbrook|53.542|9.985
20459|Hamburg|53.550|9.982
20531|Finanzamt Hamburg-Mitte-Altstadt|53.549|10.051
20533|REAL Solution Inkasso GmbH & Co. KG|53.551|10.034
20535|Hamburg Hamm-Nord|53.560|10.049
20537|Hamburg Borgfelde|53.551|10.051
20539|Hamburg|53.530|10.022
20901|Techniker Krankenkasse|53.583|10.045
20903|Techniker Krankenkasse|53.583|10.045
20911|Advigon Versicherung AG|53.560|9.992
20912|Techniker Krankenkasse|53.583|10.045
20913|Techniker Krankenkasse|53.583|10.045
20914|Techniker Krankenkasse|53.583|10.045
20915|Techniker Krankenkasse|53.583|10.045
21027|Körber-Stiftung|53.491|10.195
21029|Hamburg Altengamme|53.468|10.231
21031|Hamburg|53.506|10.204
21033|Hamburg Bergedorf|53.506|10.175
21035|Hamburg|53.487|10.135
21037|Hamburg Kirchwerder|53.468|10.142
21039|Hamburg|53.453|10.251
21071|Freie und Hansestadt Hamburg Bezirksamt Harburg|53.461|9.980
21073|Hamburg Harburg|53.458|9.973
21075|Hamburg Hausbruch|53.459|9.935
21077|Hamburg|53.433|9.984
21079|Hamburg Heimfeld|53.459|9.988
21105|GoodMills Deutschland GmbH|53.501|9.983
21107|Hamburg Wilhelmsburg|53.510|9.978
21109|Hamburg Veddel|53.501|10.019
21129|Hamburg|53.521|9.884
21147|Hamburg Neugraben-Fischbek|53.477|9.851
21149|Hamburg|53.470|9.862
21170|Deutsche Post AG Niederlassung BRIEF Hamburg Süd|53.482|9.904
21172|Medico-Lab GmbH|53.327|10.204
21175|Nord-Ostsee Automobile SE & Co. KG|53.481|10.206
21217|Seevetal|53.419|10.021
21218|Seevetal|53.400|9.967
21220|Seevetal|53.366|10.048
21224|Rosengarten|53.407|9.926
21227|Bendestorf|53.336|9.961
21228|Harmstorf|53.350|9.983
21244|Buchholz in der Nordheide|53.326|9.868
21255|Kakenstorf|53.283|9.700
21256|Handeloh|53.246|9.839
21258|Heidenau|53.317|9.667
21259|Otter|53.240|9.742
21261|Welle|53.240|9.802
21266|Jesteburg|53.310|9.953
21271|Asendorf|53.280|9.998
21272|Egestorf|53.193|10.063
21274|Undeloh|53.197|9.976
21279|Appel|53.358|9.752
21332|Die Sparkasse|53.250|10.407
21333|Agentur für Arbeit Lüneburg|53.245|10.407
21335|Lüneburg|53.233|10.408
21337|Lüneburg|53.256|10.440
21339|Lüneburg|53.260|10.397
21354|Bleckede|53.290|10.734
21357|Bardowick|53.333|10.388
21358|Mechtersen|53.283|10.317
21360|Vögelsen|53.275|10.354
21365|Adendorf|53.282|10.438
21368|Dahlem|53.188|10.750
21369|Nahrendorf|53.174|10.814
21371|Tosterglope|53.210|10.819
21376|Garlstorf|53.226|10.137
21379|Lüdersburg|53.307|10.532
21380|Artlenburg|53.372|10.488
21382|Brietlingen|53.333|10.450
21385|Rehlingen|53.124|10.217
21386|Betzendorf|53.138|10.313
21388|Soderstorf|53.143|10.148
21391|Dachtmissen|53.252|10.334
21394|Westergellersen|53.227|10.300
21395|Tespe|53.396|10.411
21397|Vastorf|53.213|10.534
21398|Neetze|53.265|10.621
21400|Reinstorf|53.234|10.573
21401|Thomasburg|53.233|10.667
21403|Wendisch Evern|53.217|10.467
21406|Barnstedt|53.158|10.383
21407|Deutsch Evern|53.200|10.433
21409|Embsen|53.176|10.346
21421|Dorothea Halle GmbH|53.364|10.191
21423|Winsen (Luhe)|53.383|10.237
21435|Stelle|53.384|10.111
21436|Marschacht|53.415|10.375
21438|Brackel|53.300|10.049
21439|Marxen|53.312|10.004
21441|Garstedt|53.285|10.161
21442|Toppenstedt|53.264|10.114
21444|Vierhöfen|53.267|10.217
21445|Wulfsen|53.300|10.150
21447|Handorf|53.341|10.347
21449|Radbruch|53.317|10.283
21462|Papier Union GmbH & Co. KG|53.525|10.240
21465|Reinbek|53.508|10.249
21481|Schnakenbek|53.383|10.551
21483|Wangelau|53.417|10.550
21493|Groß Pampau|53.550|10.520
21500|Beco Technic GmbH|53.433|10.380
21502|Worth|53.443|10.417
21509|Glinde|53.544|10.200
21514|Büchen|53.512|10.630
21516|Schulendorf|53.528|10.588
21521|Dassendorf|53.517|10.317
21522|Hohnstorf (Elbe)|53.356|10.570
21524|Brunstorf|53.493|10.425
21526|Hohenhorn|53.477|10.365
21527|Kollow|53.467|10.467
21529|Kröppelshagen-Fahrendorf|53.490|10.317
21614|Buxtehude|53.467|9.686
21629|Neu Wulmstorf|53.423|9.790
21635|Jork|53.532|9.681
21640|Nottensdorf|53.495|9.588
21641|Apensen|53.433|9.617
21643|Beckdorf|53.417|9.617
21644|Sauensiek|53.383|9.600
21646|Halvesbostel|53.355|9.598
21647|Moisburg|53.406|9.699
21649|Regesbostel|53.383|9.650
21676|Agentur für Arbeit Stade|53.602|9.482
21677|Elbe Kliniken Stade-Buxtehude GmbH|53.600|9.480
21680|Stade|53.591|9.485
21682|Stade|53.608|9.469
21683|Stade|53.600|9.483
21684|Agathenburg|53.580|9.508
21698|Harsefeld|53.454|9.450
21702|Ahlerstedt|53.400|9.450
21706|Drochtersen|53.710|9.385
21709|Burweg|53.614|9.305
21710|Engelschoff|53.667|9.333
21712|Großenwörden|53.683|9.267
21714|Hammah|53.617|9.367
21717|Fredenbeck|53.526|9.424
21720|Grünendeich|53.558|9.612
21723|Hollern-Twielenfleth|53.600|9.550
21726|Kranenburg|53.583|9.250
21727|Estorf|53.576|9.203
21729|Freiburg (Elbe)|53.833|9.283
21730|Balje|53.833|9.133
21732|Krummendeich|53.831|9.204
21734|Oederquart|53.803|9.237
21737|Wischhafen|53.783|9.317
21739|Dollern|53.533|9.550
21745|Hemmoor|53.687|9.155
21755|Hechthausen|53.640|9.239
21756|Osten|53.700|9.200
21762|Osterbruch|53.794|8.921
21763|Neuenkirchen|53.777|8.894
21765|Nordleda|53.767|8.833
21769|Lamstedt|53.600|9.100
21770|Mittelstenahe|53.650|9.033
21772|Stinstedt|53.661|8.972
21775|Ihlienworth|53.696|8.917
21776|Wanna|53.750|8.800
21781|Cadenberge|53.769|9.063
21782|Bülkau|53.746|8.978
21784|Geversdorf|53.800|9.083
21785|Neuhaus an der Oste|53.809|9.017
21787|Oberndorf|53.750|9.150
21789|Wingst|53.736|9.081
22032|Hanseatische Krankenkasse|53.577|10.079
22033|Sky Deutschland GmbH|48.191|11.657
22034|Hanseatische Krankenkasse Beitragsabteilung|53.577|10.079
22035|BOESCHE Staatliche Lotterieeinnahme|53.580|10.121
22036|Mercedes-Benz AG LN 164/34540|53.589|10.093
22037|Deutsche Rentenversicherung Nord|53.592|10.107
22039|Jungheinrich AG|53.573|10.080
22041|Hamburg Wandsbek|53.577|10.086
22043|Hamburg|53.573|10.119
22045|Hamburg Jenfeld|53.583|10.127
22047|Hamburg|53.588|10.089
22049|Hamburg Wandsbek|53.581|10.062
22078|Norddeutsche Blindenhörbücherei e.V.|53.574|10.012
22079|AOK Rheinland / Hamburg - Die Gesundheitskasse|53.567|10.059
22081|Hamburg|53.576|10.044
22083|Hamburg Barmbek-Süd|53.578|10.039
22085|Hamburg|53.577|10.019
22087|Hamburg Eilbek|53.566|10.026
22089|Hamburg|53.564|10.055
22102|KG Ritz Messwandler GmbH & Co.|53.547|10.085
22111|Hamburg Billstedt|53.541|10.103
22113|Oststeinbek|53.528|10.124
22115|Hamburg|53.528|10.147
22117|Hamburg Billstedt|53.540|10.126
22119|Hamburg|53.550|10.109
22139|Bip Sossong GmbH Bärbel Sossong|53.661|10.312
22140|Catharina Reisen u. Vertriebs GmbH|53.655|10.292
22143|Hamburg Rahlstedt|53.608|10.180
22145|Hamburg|53.608|10.176
22147|Hamburg Rahlstedt|53.609|10.148
22149|Hamburg Tonndorf|53.589|10.161
22159|Hamburg|53.612|10.117
22175|Hamburg Bramfeld|53.617|10.086
22177|Hamburg|53.612|10.069
22179|Hamburg Bramfeld|53.609|10.086
22222|Kasse.Hamburg|53.562|9.912
22276|ERGO Lebensversicherung AG Aktion|53.601|10.018
22277|Betriebs-Center für Banken AG|53.604|10.027
22278|interServ GmbH Center Hamburg interscan Zustellurkunden|53.606|10.016
22279|Deutsche Postbank AG Niederlassung Hamburg (Giro)|53.604|10.027
22280|Deutsche Postbank AG Niederlassung Hamburg (Giro)|53.604|10.027
22281|Verwaltungs-Berufsgenossenschaft Hauptverwaltung|53.601|9.990
22282|Deutsche Post AG Auftragserfassung Pressepost|53.564|9.941
22283|Deutsche Postbank AG Niederlassung Hamburg (Spar)|53.604|10.027
22284|Sodexo Services GmbH|53.621|10.014
22287|ERGO Lebensversicherung AG|53.601|10.018
22288|Jahreszeiten-Verlag|53.578|9.999
22290|Tchibo|53.607|10.019
22291|EDEKABANK AG|53.602|10.023
22292|Deutsche Telekom AG Direktion Hamburg|53.604|10.019
22293|Logica-CMG GmbH & Co. KG|53.583|10.028
22294|Hansa Baugenossenschaft eG|53.587|10.051
22297|Hamburg|53.602|10.013
22299|Hamburg Winterhude|53.596|10.007
22301|Hamburg|53.590|10.008
22303|Hamburg Winterhude|53.595|10.027
22305|Hamburg|53.592|10.046
22307|Hamburg Barmbek-Nord|53.598|10.047
22309|Hamburg Ohlsdorf|53.612|10.051
22331|Allgemeine Deutsche Schiffszimmerer Genossenschaft eG|53.624|10.022
22332|Dt. Lufthansa AG|53.622|9.997
22335|Hamburg Alsterdorf|53.622|10.014
22337|Hamburg|53.622|10.035
22339|Hamburg Hummelsbüttel|53.651|10.043
22357|Brigitta Winter (Mutter und Kind Dienst)|53.655|10.105
22359|Hamburg|53.653|10.163
22389|Krauth und Timmermann GmbH|53.662|10.079
22391|Hamburg Bramfeld|53.643|10.082
22393|Hamburg|53.647|10.090
22395|Hamburg Sasel|53.667|10.123
22397|Hamburg Wohldorf-Ohlstedt|53.703|10.106
22399|Hamburg Poppenbüttel|53.660|10.073
22413|AK Ochsenzoll|53.674|10.003
22415|Hamburg Fuhlsbüttel|53.649|10.012
22417|Hamburg Hummelsbüttel|53.663|10.034
22419|Hamburg|53.665|10.007
22451|IKEA|53.620|9.957
22453|Hamburg Niendorf|53.614|9.978
22455|Hamburg|53.636|9.955
22457|Hamburg Niendorf|53.627|9.923
22459|Hamburg|53.624|9.931
22520|Finanzamt Hamburg-Am Tierpark|53.595|9.944
22521|IKK classic|53.595|9.925
22523|Hamburg Eidelstedt|53.608|9.910
22525|Hamburg Eimsbüttel|53.592|9.918
22527|Hamburg Eimsbüttel|53.593|9.940
22529|Hamburg|53.602|9.961
22545|ALFONS HAAR Maschinenbau GmbH & Co.KG|53.581|9.852
22547|Hamburg Osdorf|53.589|9.883
22549|Hamburg Lurup|53.578|9.865
22557|Berendsohn AG|53.582|9.770
22559|Hamburg Rissen|53.589|9.761
22585|Ortsamt Blankenese|53.565|9.809
22587|Hamburg|53.569|9.802
22589|Hamburg Iserbrook|53.578|9.808
22603|Reemtsma Cigaretten Fabriken GmbH|53.574|9.884
22605|Hamburg|53.560|9.886
22607|Hamburg Bahrenfeld|53.566|9.879
22609|Hamburg|53.566|9.865
22743|AstraZeneca GmbH|53.559|9.909
22744|Broadway Musical Management GmbH|53.560|9.959
22745|Greenpeace e.V.|53.542|10.002
22746|Euler Hermes Deutschland AG|53.562|9.912
22747|Amtsgericht Hamburg Zweigstelle Altona|53.556|9.943
22748|Siemssen & Co. GmbH|53.546|9.937
22750|Verlagsgruppe Milchstraße|53.564|9.995
22754|Sparda - Bank Hamburg eG|53.554|9.936
22755|Holsten-Brauerei AG|53.562|9.946
22756|Wüstenrot Bausparkasse AG|53.558|10.021
22758|Amtsgericht Hamburg-Altona|53.551|9.940
22761|Hamburg Bahrenfeld|53.568|9.910
22763|Hamburg|53.555|9.908
22765|Hamburg Ottensen|53.554|9.936
22767|Hamburg|53.551|9.939
22769|Hamburg Altona-Altstadt|53.562|9.945
22776|DAK - Deutsche Angestellten Krankenkasse Bayern und NRW|53.549|10.019
22777|DAK - Deutsche Angestellten Krankenkasse Bayern und NRW|53.549|10.019
22778|DAK-Gesundheit|53.549|10.019
22779|DAK-Gesundheit|53.549|10.019
22780|Techem BBK Energie GmbH|50.145|8.560
22781|Yves Rocher GmbH Finanzbuchhaltung|48.739|9.110
22782|Reemtsma Cigaretten GmbH|53.575|9.887
22783|Deutsche Postbank AG Niederlassung Hamburg (Giro)|53.604|10.027
22785|Deutsche Post AG NL BRIEF|53.566|9.936
22787|Deutsche Telekom Kundenniederlassung Hamburg|53.601|10.027
22788|DAK-Deutsche Angestellten-Krankenkasse Hauptgeschäftsstelle|53.549|10.019
22789|DAK-Deutsche Angestellten-Krankenkasse Hauptgeschäftsstelle|53.549|10.019
22790|Nord-Ostsee Automobile SE & Co. KG|53.649|10.035
22791|Hanseatisches Wein- und Sekt-Kontor Hawesko GmbH|53.559|9.909
22792|Barclays Bank Ireland PLC|53.562|9.916
22794|Deutsche Post AG Direkt Marketing Center Hamburg GWK|53.574|9.887
22795|DP CSC Deutsche Post Customer Service Center|53.582|10.028
22796|UniCredit Bank AG|53.550|9.991
22797|Baloise Lebensversicherungs AG Deutschland|53.550|9.978
22799|Deutsche Telekom Hamburg Kundenniederlassung|53.601|10.027
22839|Tesa SE|53.669|9.968
22841|Rewe & Co. oHG Niederlassung Norderstedt|53.756|9.968
22842|Albert Eisele|53.681|9.988
22844|Norderstedt|53.725|10.012
22846|Norderstedt|53.710|9.995
22848|Norderstedt|53.674|9.983
22850|Norderstedt|53.685|9.998
22851|Norderstedt|53.687|10.037
22865|SPAR Inkassokontor GmbH & Co. KG|53.594|9.835
22866|Verkehrsbetriebe Hamburg-Holstein GmbH|53.602|9.836
22867|SPAR Handels-Aktiengesellschaft|53.594|9.835
22869|Schenefeld|53.600|9.850
22876|Astra GmbH|53.576|9.734
22880|Wedel|53.584|9.698
22885|Barsbüttel|53.567|10.167
22889|Tangstedt|53.733|10.083
22923|Stadtverwaltung|53.681|10.252
22926|Ahrensburg|53.675|10.226
22927|Großhansdorf|53.667|10.283
22929|Rausdorf|53.606|10.422
22939|Getriebebau Nord GmbH & Co. KG|53.730|10.266
22941|Bargteheide|53.731|10.242
22946|Trittau|53.606|10.392
22949|Ammersbek|53.700|10.200
22952|Lütjensee|53.650|10.367
22955|Hoisdorf|53.650|10.317
22956|Grönwohld|53.642|10.408
22958|Kuddewörde|53.583|10.400
22959|Linau|53.645|10.469
22962|Siek|53.633|10.300
22964|Steinburg|53.717|10.400
22965|Todendorf|53.695|10.348
22967|Tremsbüttel|53.744|10.310
22969|Witzhave|53.567|10.333
23533|Stadtwerke Lübeck Gruppe GmbH|53.848|10.673
23538|Universitätsklinikum Schleswig-Holstein Campus Lübeck|53.836|10.711
23539|Lübeck|53.870|10.687
23540|Finanzamt Lübeck|53.852|10.681
23541|Agentur für Arbeit Lübeck|53.851|10.681
23542|Drägerwerk AG & Co. KGaA Accounts Payable|53.857|10.669
23543|Lübecker Nachrichten Verlagsgruppe|53.855|10.631
23544|Deutsche Rentenversicherung Nord|53.864|10.650
23546|Deutsche Telekom AG Niederlassung Lübeck|53.872|10.666
23547|Sparkasse zu Lübeck|53.867|10.682
23552|Lübeck|53.868|10.685
23554|Lübeck|53.876|10.675
23556|Lübeck|53.867|10.648
23558|Lübeck|53.861|10.661
23560|Lübeck|53.847|10.684
23562|Lübeck|53.851|10.703
23564|Lübeck|53.870|10.699
23566|Lübeck|53.866|10.732
23568|Lübeck|53.892|10.758
23569|Lübeck|53.917|10.807
23570|Lübeck|53.867|10.700
23590|Deutsche Post AG Niederlassung BRIEF Lübeck|53.863|10.604
23611|Bad Schwartau|53.919|10.697
23615|PVZ Pressevertriebszentrale GmbH & Co. KG|53.890|10.632
23616|Club Verwaltungs OHG|53.890|10.632
23617|Stockelsdorf|53.892|10.647
23619|Mönkhagen|53.875|10.542
23623|Ahrensbök|54.009|10.574
23626|Ratekau|53.950|10.733
23627|Groß Grönau|53.783|10.742
23628|Krummesse|53.775|10.658
23629|Sarkwitz|54.003|10.710
23669|Timmendorfer Strand|53.995|10.777
23683|Scharbeutz|54.035|10.732
23684|Scharbeutz|54.033|10.750
23689|Pansdorf, Holstein|53.986|10.708
23701|Eutin|54.101|10.674
23714|Malente|54.186|10.621
23715|Bosau|54.098|10.436
23717|Kasseedorf|54.167|10.717
23719|Glasau|54.050|10.517
23730|Neustadt in Holstein|54.120|10.824
23738|Lensahn|54.217|10.900
23743|Grömitz|54.150|10.967
23744|Schönwalde am Bungsberg|54.183|10.750
23746|Kellenhusen|54.193|11.062
23747|Dahme|54.217|11.083
23749|Grube|54.233|11.033
23758|Wangels|54.290|10.917
23769|Fehmarn|54.438|11.194
23774|Heiligenhafen|54.370|10.980
23775|Großenbrode|54.383|11.083
23777|Heringsdorf|54.301|11.007
23779|Neukirchen|54.324|11.014
23791|Möbel Kraft|53.938|10.299
23792|Finanzamt|53.934|10.306
23795|Fahrenkrug|53.943|10.314
23812|Wahlstedt|53.952|10.206
23813|Blunk|54.013|10.340
23815|Geschendorf|53.921|10.450
23816|Leezen|53.867|10.267
23818|Neuengörs|53.900|10.383
23820|Pronstorf|53.950|10.467
23821|Rohlstorf|53.967|10.389
23823|Seedorf|54.050|10.417
23824|Damsdorf|54.054|10.318
23826|Bark|53.900|10.183
23827|Wensin|53.983|10.417
23829|Wittenborn|53.911|10.227
23840|MX Mercury Beteiligungen GmbH|53.802|10.388
23841|Agentur für Arbeit Bad Oldesloe|53.809|10.382
23843|Bad Oldesloe|53.797|10.342
23845|Oering|53.857|10.317
23847|Bliestorf|53.750|10.483
23858|Feldhorst|53.833|10.500
23860|Klein Wesenberg|53.808|10.558
23863|Nienwohld|53.768|10.188
23864|Werbeservice Danger|53.799|10.135
23866|Nahe|53.800|10.133
23867|Sülfeld|53.800|10.233
23869|Elmenhorst|53.767|10.267
23879|Mölln|53.617|10.687
23881|Breitenfelde|53.617|10.617
23883|Hollenbek|53.605|10.792
23896|Ritzerau|53.657|10.583
23898|Kühsen|53.683|10.527
23899|Gudow|53.544|10.752
23909|Giesensdorf|53.700|10.767
23911|Pogeez|53.700|10.750
23919|Behlendorf|53.717|10.633
23923|Groß Siemz|53.833|10.911
23935|Arla Foods Deutschland GmbH Niederlassung Upahl|53.826|11.227
23936|Grevesmühlen|53.842|11.148
23942|Kalkhorst|53.953|10.975
23944|Ostseebad Boltenhagen|53.988|11.202
23946|Boltenhagen|53.983|11.217
23948|Klütz|53.929|11.153
23952|Wismar, Mecklenburg|53.888|11.462
23966|Wismar|53.892|11.464
23968|Gramkow|53.902|11.376
23970|Benz|53.893|11.517
23972|Dorf Mecklenburg|53.850|11.467
23974|Blowatz|53.945|11.534
23992|Zurow|53.889|11.708
23996|Bobitz|53.804|11.388
23999|Insel Poel|54.000|11.433
24088|HUK-Coburg|54.316|10.128
24090|Deutsche Post AG Direkt Marketing Center Kiel|54.275|10.161
24091|Investitionsbank Schleswig-Holstein|54.322|10.134
24094|Finanzamt Kiel-Nord|54.345|10.133
24095|Finanzamt Kiel|54.333|10.139
24096|Finanzministerium des Landes Schleswig Holstein Amt für Informationstechnik|54.333|10.139
24097|Provinzial Versicherungsanstalten Schleswig Holstein|54.315|10.132
24098|Christian-Albrechts-Universität zu Kiel|54.338|10.128
24099|Landeshauptstadt Kiel|54.322|10.134
24100|Radio Schleswig-Holstein KG GmbH & Co.|54.324|10.134
24103|Kiel|54.321|10.133
24105|Kiel|54.335|10.135
24106|Kiel|54.351|10.120
24107|Kiel|54.333|10.049
24109|Melsdorf|54.319|10.042
24111|Kiel|54.333|10.133
24113|Molfsee|54.284|10.091
24114|Kiel|54.316|10.130
24116|Kiel|54.325|10.121
24118|Kiel|54.333|10.118
24119|Kronshagen|54.333|10.083
24130|thyssenkrupp Marine Systems GmbH Geschäftsbereich Submarines|54.309|10.138
24131|Agentur für Arbeit Kiel|54.309|10.133
24143|Kiel|54.306|10.145
24145|Kiel|54.333|10.133
24146|Kiel|54.333|10.133
24147|Kiel|54.321|10.174
24148|Kiel|54.319|10.170
24149|Kiel|54.333|10.133
24159|Kiel|54.397|10.150
24161|Altenholz|54.400|10.133
24180|Deutsche Post AG Niederlassung BRIEF Kiel|54.275|10.161
24211|Preetz|54.233|10.278
24214|Schinkel|54.400|9.983
24217|Krummbek|54.389|10.367
24220|Techelsdorf|54.226|10.067
24222|Schwentinental|54.294|10.217
24223|Raisdorf|54.281|10.249
24226|Heikendorf|54.367|10.200
24229|Schwedeneck|54.433|10.126
24232|Dobersdorf|54.326|10.257
24235|Wendtorf|54.400|10.267
24238|Martensrade|54.283|10.430
24239|Achterwehr|54.313|9.966
24241|Schierensee|54.208|10.017
24242|Felde|54.300|9.933
24244|Felm|54.417|10.050
24245|Klein Barkau|54.222|10.155
24247|Rodenbek|54.283|10.033
24248|Mönkeberg|54.350|10.183
24250|Löptin|54.183|10.180
24251|Osdorf|54.433|10.017
24253|Probsteierhagen|54.364|10.308
24254|Rumohr|54.256|10.024
24256|Fargau-Pratjau|54.333|10.350
24257|Köhn|54.358|10.479
24259|Westensee|54.275|9.896
24300|AOK Schleswig-Holstein Direktion|54.283|10.162
24306|Wittmoldt|54.167|10.423
24321|Giekau|54.319|10.578
24326|Ascheberg|54.117|10.344
24327|Kletkamp|54.250|10.633
24329|Dannau|54.241|10.517
24340|Gammelby|54.467|9.817
24349|Ostseebad Damp / Damp Holding|54.586|10.022
24351|Thumby|54.583|9.926
24354|Rieseby|54.524|9.787
24357|Fleckeby|54.483|9.700
24358|Ascheffel|54.433|9.700
24360|Barkelsby|54.500|9.833
24361|Damendorf|54.400|9.733
24363|Holtsee|54.400|9.850
24364|Holzdorf|54.550|9.883
24366|Loose|54.517|9.883
24367|Osterby|54.450|9.750
24369|Waabs|54.533|9.983
24376|Arnis|54.661|9.931
24392|Brebel|54.633|9.800
24395|Kronsgaard|54.750|9.900
24398|Brodersby|54.620|9.970
24399|Arnis|54.630|9.932
24401|Böel|54.650|9.717
24402|Esgrus|54.717|9.783
24404|Maasholm|54.683|9.983
24405|Rügge|54.675|9.742
24407|Oersberg|54.650|9.850
24409|Stoltebüll|54.700|9.883
24530|Agentur für Arbeit Neumünster|54.068|9.987
24531|Karl Wachholtz Verlag GmbH & Co. KG|54.074|9.988
24534|Neumünster|54.072|9.983
24536|Neumünster|54.104|10.014
24537|Neumünster|54.089|9.978
24539|Neumünster|54.061|9.998
24558|Henstedt-Ulzburg|53.794|10.029
24568|Oersdorf|53.839|9.991
24576|Bad Bramstedt|53.921|9.843
24582|Bissee|54.171|10.041
24589|Schülp bei Nortorf|54.175|9.875
24594|Grauel|54.100|9.694
24598|Heidmühlen|54.000|10.067
24601|Ruhwinkel|54.106|10.217
24610|Gönnebek|54.044|10.206
24613|Wiedenborstel|54.063|9.772
24616|Hasenkrug|53.983|9.817
24619|Tarbek|54.067|10.233
24620|Bönebüttel|54.083|10.067
24622|Gnutz|54.133|9.817
24623|Großenaspe|53.983|9.967
24625|Negenharrie|54.130|10.062
24626|Groß Kummerfeld|54.050|10.083
24628|Hartenholm|53.899|10.059
24629|Kisdorf|53.817|10.017
24631|Langwedel|54.210|9.928
24632|Heidmoor|53.850|9.867
24634|Padenstedt|54.042|9.892
24635|Daldorf|54.017|10.208
24637|Schillsdorf|54.117|10.133
24638|Schmalensee|54.083|10.271
24640|Schmalfeld|53.892|9.975
24641|Stuvenborn|53.842|10.112
24643|Struvenhütten|53.867|10.050
24644|Timmaspe|54.140|9.933
24646|Warder|54.217|9.883
24647|Wasbek|54.062|9.899
24649|Wiemersdorf|53.951|9.895
24768|Rendsburg|54.307|9.663
24782|Büdelsdorf|54.326|9.670
24783|Osterrönfeld|54.290|9.699
24784|Westerrönfeld|54.283|9.650
24787|Fockbek|54.300|9.600
24790|Haßmoor|54.313|9.750
24791|Alt Duvenstedt|54.367|9.650
24793|Oldenhütten|54.167|9.767
24794|Neu Duvenstedt|54.367|9.710
24796|Bovenau|54.333|9.873
24797|Breiholz|54.219|9.553
24799|Christiansholm|54.317|9.417
24800|Elsdorf-Westermühlen|54.267|9.517
24802|Groß Vollstedt|54.233|9.850
24803|Erfde|54.292|9.325
24805|Hamdorf|54.221|9.484
24806|Sophienhamm|54.292|9.483
24808|Jevenstedt|54.233|9.667
24809|Nübbel|54.267|9.617
24811|Owschlag|54.404|9.633
24813|Schülp bei Rendsburg|54.267|9.633
24814|Sehestedt|54.367|9.817
24816|Stafstedt|54.167|9.650
24817|Tetenhusen|54.350|9.500
24819|Haale|54.150|9.567
24837|Schleswig|54.522|9.559
24848|Alt Bennebek|54.408|9.467
24850|Hüsby|54.517|9.483
24852|Süderhackstedt|54.608|9.342
24855|Jübek|54.575|9.408
24857|Fahrdorf|54.500|9.633
24860|Klappholz|54.617|9.583
24861|Bergenhusen|54.383|9.317
24863|Börm|54.400|9.383
24864|Goltoft|54.542|9.717
24866|Busdorf|54.491|9.550
24867|Dannewerk|54.483|9.500
24869|Dörpstedt|54.433|9.367
24870|Ellingstedt|54.475|9.411
24872|Groß Rheide|54.441|9.435
24873|Havetoft|54.650|9.517
24875|Havetoftloit|54.662|9.559
24876|Hollingstedt|54.459|9.337
24878|Lottorf|54.453|9.552
24879|Neuberend|54.567|9.525
24881|Nübel|54.567|9.583
24882|Schaalby|54.550|9.633
24884|Selk|54.467|9.592
24885|Sieverstedt|54.642|9.470
24887|Silberstedt|54.517|9.383
24888|Steinfeld|54.608|9.725
24890|Stolk|54.592|9.567
24891|Schnarup-Thumby|54.641|9.644
24893|Taarstedt|54.567|9.683
24894|Tolk|54.590|9.661
24896|Treia|54.500|9.317
24897|Ulsnis|54.567|9.750
24899|Wohlde|54.406|9.299
24927|Agentur für Arbeit Flensburg|54.793|9.424
24930|Orion Versand GmbH|54.776|9.388
24932|Kraftfahrt-Bundesamt|54.813|9.464
24933|Orion-Versand GmbH & Co. KG|54.776|9.388
24937|Flensburg|54.786|9.431
24939|Flensburg|54.798|9.421
24941|Jarplund-Weding|54.751|9.415
24943|Tastrup|54.779|9.475
24944|Flensburg|54.809|9.470
24945|1&1 Versatel Deutschland GmbH Rechnungsprüfung|54.792|9.439
24955|Harrislee|54.800|9.383
24960|Glücksburg|54.818|9.558
24963|Tarp|54.662|9.385
24966|Sörup|54.717|9.667
24969|Großenwiehe|54.700|9.225
24972|Steinbergkirche|54.755|9.761
24975|Ausacker|54.758|9.550
24976|Handewitt|54.764|9.315
24977|Westerholz|54.803|9.643
24980|Hörup|54.758|9.183
24983|Handewitt|54.764|9.315
24986|Satrup|54.758|9.589
24988|Oeversee|54.709|9.428
24989|Dollerup|54.778|9.680
24991|Freienwill|54.714|9.505
24992|Jörl|54.617|9.300
24994|Medelby|54.825|9.178
24996|Sterup|54.722|9.735
24997|Wanderup|54.683|9.333
24999|Wees|54.806|9.517
25320|Agentur für Arbeit Elmshorn|53.756|9.662
25333|Agentur für Arbeit Elmshorn|53.750|9.662
25335|Bokholt-Hanredder|53.757|9.595
25336|Elmshorn|53.736|9.657
25337|Seeth-Ekholt|53.749|9.698
25348|Blomesche Wildnis|53.789|9.426
25355|Groß Offenseth-Aspern|53.788|9.768
25358|Sommerland|53.817|9.617
25361|Krempe|53.827|9.503
25364|Bokel|53.862|9.708
25365|Klein Offenseth-Sparrieshoop|53.797|9.687
25368|Kiebitzreihe|53.783|9.617
25370|Seester|53.718|9.598
25371|Seestermühe|53.700|9.567
25373|Ellerhoop|53.726|9.769
25376|Krempdorf|53.833|9.450
25377|Kollmar|53.729|9.479
25379|Herzhorn|53.783|9.483
25389|Deutsche Post AG Niederlassung BRIEF Elmshorn|53.744|9.703
25392|Kreisverwaltung Pinneberg|53.745|9.700
25404|Pinneberg|53.659|9.801
25421|Pinneberg|53.659|9.801
25429|Uetersen|53.693|9.654
25436|Moorrege|53.693|9.668
25437|Tornesch|53.704|9.731
25450|Schleswig-Holstein Netz AG|53.745|9.942
25451|Quickborn|53.728|9.909
25462|Rellingen|53.641|9.865
25469|Halstenbek|53.633|9.850
25474|Bönningstedt|53.667|9.917
25479|Ellerau|53.750|9.917
25482|Appen|53.658|9.746
25485|Hemdingen|53.767|9.863
25486|Alveslohe|53.783|9.917
25488|Holm|53.617|9.667
25489|Haseldorf|53.650|9.606
25491|Hetlingen|53.607|9.637
25492|Heist|53.650|9.650
25494|Borstel-Hohenraden|53.683|9.817
25495|Kummerfeld|53.693|9.791
25497|Prisdorf|53.683|9.750
25499|Tangstedt|53.677|9.849
25518|PROKON Regenerative Energien eG|53.960|9.484
25520|Itzehoer Versicherung|53.935|9.498
25521|Itzehoer Versicherung|53.935|9.498
25522|Novitas BKK|53.932|9.520
25524|Kollmoor|53.921|9.515
25541|Brunsbüttel|53.895|9.105
25548|Oeschebüttel|53.958|9.720
25551|Silzen|53.967|9.617
25554|Landrecht|53.943|9.374
25557|Steenfeld|54.125|9.421
25560|Hadenfeld|54.052|9.467
25563|Wulfsmoor|53.928|9.767
25566|Lägerdorf|53.875|9.584
25569|Krempermoor|53.882|9.459
25572|Kudensee|53.927|9.253
25573|Beidenfleth|53.879|9.413
25575|Beringstedt|54.117|9.533
25576|Brokdorf|53.864|9.323
25578|Dägeling|53.872|9.533
25579|Rade|54.000|9.754
25581|Hennstedt|54.033|9.708
25582|Hohenaspe|53.997|9.521
25584|Holstenniendorf|54.046|9.354
25585|Tackesdorf|54.158|9.483
25587|Münsterdorf|53.902|9.541
25588|Oldendorf|53.977|9.434
25590|Osterstedt|54.108|9.574
25591|Ottenbüttel|53.971|9.504
25593|Christinenthal|54.058|9.558
25594|Vaale|53.988|9.383
25596|Wacken|54.029|9.381
25597|Westermoor|53.913|9.624
25599|Wewelsfleth|53.850|9.400
25693|Trennewurth|53.992|9.096
25704|Nordermeldorf|54.092|9.069
25709|Helse|53.951|8.997
25712|Burg (Dithmarschen)|54.011|9.224
25715|Averlak|53.950|9.133
25718|Friedrichskoog|54.017|8.917
25719|Busenwurth|54.029|9.044
25721|Eggstedt|54.050|9.267
25724|Neufelderkoog|53.900|9.017
25725|Bornholt|54.092|9.317
25727|Krumstedt|54.049|9.183
25729|Windbergen|54.050|9.117
25742|Nord-Ostsee Automobile SE & Co. KG|54.195|9.125
25744|Agentur für Arbeit Heide|54.202|9.100
25746|Lohe-Rickelshof|54.200|9.076
25761|Warwerort|54.150|8.874
25764|Reinsbüttel|54.212|8.917
25767|Albersdorf|54.165|9.320
25770|Lieth|54.153|9.064
25774|Groven|54.308|9.020
25776|Rehm-Flehde-Bargen|54.311|9.079
25779|Wiemerstedt|54.283|9.150
25782|Hövede|54.217|9.270
25785|Odderade|54.139|9.183
25786|Dellstedt|54.233|9.367
25788|Wallen|54.290|9.250
25791|Linden|54.242|9.183
25792|Strübbel|54.252|8.979
25794|Dörpling|54.267|9.305
25795|Stelle-Wittenwurth|54.251|9.070
25797|Wöhrden|54.167|9.000
25799|Wrohm|54.213|9.382
25813|Schwesing|54.460|9.068
25821|Almdorf|54.602|9.000
25826|Sankt Peter-Ording|54.304|8.641
25832|Tönning|54.326|8.923
25836|Katharinenheerd|54.324|8.782
25840|Koldenbüttel|54.380|9.077
25842|Bargum|54.675|8.933
25845|Elisabeth-Sophien-Koog|54.507|8.885
25849|Pellworm|54.516|8.645
25850|Behrendorf|54.567|9.242
25852|Bordelum|54.633|8.933
25853|Bohmstedt|54.583|9.050
25855|Haselund|54.600|9.183
25856|Hattstedtermarsch|54.533|9.000
25858|Högel|54.650|9.067
25859|Hooge|54.570|8.548
25860|Olderup|54.533|9.083
25862|Goldebek|54.667|9.133
25863|Langeneß|54.633|8.633
25864|Löwenstedt|54.622|9.173
25866|Mildstedt|54.467|9.100
25868|Norderstapel|54.360|9.241
25869|Gröde|54.633|8.717
25870|Oldenswort|54.388|8.918
25872|Ostenfeld|54.465|9.217
25873|Oldersbek|54.444|9.149
25875|Schobüll|54.509|9.006
25876|Schwabstedt|54.395|9.202
25878|Seeth|54.361|9.162
25879|Süderstapel|54.350|9.217
25881|Westerhever|54.366|8.696
25882|Tetenbüll|54.352|8.828
25884|Sollwitt|54.583|9.142
25885|Oster-Ohrstedt|54.515|9.222
25887|Winnert|54.433|9.200
25889|Witzwort|54.408|8.954
25899|Dagebüll|54.787|8.829
25917|Enge-Sande|54.775|9.006
25920|Risum-Lindholm|54.748|8.898
25923|Holm|54.850|8.890
25924|Klanxbüll|54.865|8.689
25926|Ladelund|54.845|9.002
25927|Neukirchen|54.871|8.751
25938|Oevenum|54.709|8.474
25946|Norddorf|54.651|8.354
25980|Rantum|54.861|8.303
25992|List|55.019|8.431
25996|Wenningstedt|54.936|8.330
25997|Hörnum|54.757|8.288
25999|Kampen|54.954|8.342
26060|DeutschlandCard GmbH|48.133|11.620
26066|ZBI GmbH|49.594|11.007
26090|Deutsche Post AG Niederlassung Briefpost|53.109|8.263
26101|OFFIS Team|53.149|8.200
26102|EWE NETZ GmbH|53.112|8.210
26105|Stadt Oldenburg (Oldb)|53.152|8.188
26106|Amt für regionale Landesentwicklung Weser-Ems|53.139|8.203
26107|EWE Vertrieb GmbH|53.147|8.217
26108|EWE Netz GmbH|53.139|8.196
26109|Agentur für Arbeit Oldenburg|53.141|8.225
26110|Nordwest-Zeitung Verlagsgesellschaft mbH & Co KG|53.188|8.227
26111|Carl von Ossietzky Universität Oldenburg|53.149|8.182
26114|EWE Vertrieb GmbH|53.111|8.209
26119|Deutsche Angestellten Krankenkasse|53.152|8.196
26121|Oldenburg|53.160|8.205
26122|Oldenburg|53.141|8.217
26123|Oldenburg|53.157|8.233
26125|Oldenburg|53.170|8.225
26127|Oldenburg|53.168|8.211
26129|Oldenburg|53.155|8.171
26131|Oldenburg|53.131|8.183
26133|Oldenburg|53.116|8.216
26135|Oldenburg|53.127|8.238
26158|Kurbetriebsgesellschaft Bad Zwischenahn mbH|53.183|8.020
26160|Bad Zwischenahn|53.172|8.041
26169|Friesoythe|53.023|7.858
26177|Ulla Popken Junge Mode ab Größe 42 GmbH|53.280|8.158
26178|August Brötje GmbH|53.263|8.173
26180|Rastede|53.250|8.200
26188|Edewecht|53.123|8.114
26197|Großenkneten|52.944|8.253
26203|Wardenburg|53.067|8.200
26209|Hatten|53.017|8.350
26215|Wiefelstede|53.250|8.117
26219|Bösel|53.000|7.950
26316|Varel Langendamm|53.387|8.120
26340|Zetel Zetel|53.395|7.955
26345|Bockhorn Petersgroden|53.393|8.017
26349|Jade|53.384|8.241
26379|Marinearsenal|53.528|8.131
26380|Unfallversicherung Bund und Bahn Abt. Künstlersozialkasse|53.520|8.123
26382|Wilhelmshaven|53.523|8.107
26384|Wilhelmshaven|53.539|8.144
26386|Wilhelmshaven|53.557|8.127
26388|Wilhelmshaven|53.577|8.102
26389|Wilhelmshaven|53.524|8.087
26392|Unfallversicherung Bund und Bahn|53.516|8.123
26409|Wittmund Hovel|53.589|7.774
26419|Schortens Middelsfähr|53.542|7.950
26425|NV-Versicherungen VVag|53.692|7.691
26427|Holtgast|53.633|7.650
26434|Wangerland Hooksiel|53.648|7.939
26441|Jever Jever|53.572|7.894
26446|Friedeburg Marx|53.466|7.848
26452|Sande|53.499|8.016
26465|Langeoog|53.750|7.483
26474|Spiekeroog|53.770|7.695
26486|Wangerooge|53.790|7.899
26487|Neuschoo|53.574|7.533
26489|Ochtersum Westochtersum|53.607|7.516
26506|Norden Norden|53.591|7.210
26524|Hagermarsch|53.600|7.290
26529|Osteel|53.528|7.278
26532|Großheide Menstede-Coldinne, Coldinne|53.593|7.363
26548|Norderney|53.708|7.158
26553|Dornum Nesse|53.652|7.437
26556|Eversmeer|53.600|7.450
26571|Juist|53.678|6.996
26579|Baltrum|53.728|7.371
26603|Aurich|53.472|7.478
26605|Aurich Haxtum|53.474|7.518
26607|Aurich|53.484|7.515
26623|Schecker GmbH|53.500|7.388
26624|Südbrookmerland Uthwerdum|53.475|7.352
26629|Großefehn Westgroßefehn|53.392|7.599
26632|Ihlow Westerende-Holzloog|53.413|7.400
26639|Wiesmoor Marcardsmoor|53.415|7.723
26653|Amtsgericht|53.255|7.929
26655|Westerstede|53.257|7.927
26670|Uplengen|53.306|7.751
26676|Barßel|53.170|7.750
26683|Saterland|53.103|7.683
26689|Apen|53.226|7.749
26721|Emden|53.370|7.203
26723|Emden|53.367|7.217
26725|Emden|53.353|7.218
26736|Krummhörn Canum|53.435|7.091
26757|Borkum|53.581|6.691
26759|Hinte Suurhusen|53.417|7.194
26786|Agentur für Arbeit Leer|53.232|7.458
26787|Deutsche Telekom AG Niederlassung Leer|53.232|7.457
26789|Leer (Ostfriesland)|53.235|7.475
26802|Moormerland|53.311|7.423
26810|Westoverledingen|53.169|7.461
26817|Rhauderfehn|53.136|7.575
26826|Weener|53.163|7.351
26831|Bunderhee|53.183|7.267
26835|Neukamperfehn|53.305|7.592
26842|Ostrhauderfehn|53.133|7.617
26844|Jemgum|53.267|7.383
26845|Nortmoor|53.246|7.572
26847|Detern|53.209|7.674
26849|Filsum|53.242|7.628
26869|Allgemeine Ortskrankenkasse|53.079|7.393
26871|Papenburg|53.077|7.404
26892|Heede|52.965|7.333
26897|Breddenberg|52.988|7.622
26899|Rhede|53.060|7.271
26901|Lorup|52.919|7.676
26903|Surwold|52.978|7.515
26904|Börger|52.912|7.536
26906|Dersum|52.961|7.274
26907|Walchum|52.927|7.283
26909|Neubörger|52.981|7.431
26919|Brake|53.325|8.465
26930|Georg Roll Briefmarken GmbH|53.237|8.460
26931|Elsfleth|53.237|8.457
26935|Stadland|53.383|8.383
26936|Stadland|53.383|8.383
26937|Stadland|53.383|8.383
26939|Ovelgönne|53.342|8.422
26954|Nordenham|53.486|8.481
26969|Butjadingen|53.547|8.335
27209|Abfall Wirtschaftsgesellschaft mbh|52.824|8.699
27211|Bassum|52.851|8.728
27232|Sulingen|52.684|8.809
27239|Twistringen|52.799|8.642
27243|Colnrade|52.918|8.586
27245|Bahrenborstel|52.595|8.809
27246|Borstel|52.665|9.020
27248|Ehrenburg|52.750|8.700
27249|Mellinghausen|52.700|8.891
27251|Neuenkirchen|52.755|8.759
27252|Schwaförden|52.738|8.830
27254|Siedenburg|52.705|8.953
27257|Affinghausen|52.788|8.860
27259|Wehrbleck|52.623|8.690
27270|VBS Bastel-Service|52.926|9.282
27279|Agentur für Arbeit Verden|52.923|9.240
27280|Vereinigte Informationssysteme Tierhaltung (VIT)|52.923|9.239
27281|Vereinigte Informationssysteme Tierhaltung (VIT)|52.923|9.234
27283|Verden (Aller)|52.921|9.248
27298|DaSo Marketing GmbH|52.984|9.184
27299|Langwedel|52.979|9.185
27305|Süstedt|52.829|8.922
27308|Kirchlinteln|52.942|9.318
27313|Dörverden|52.850|9.233
27317|Volksbank Niedersachsen-Mitte eG|52.805|9.135
27318|Hilgermissen|52.833|9.140
27321|Thedinghausen|52.953|9.017
27324|Gandesbergen|52.780|9.219
27327|Schwarme|52.888|9.039
27330|Asendorf|52.772|9.005
27333|Schweringen|52.750|9.134
27336|Frankenfeld|52.783|9.392
27337|Blender|52.917|9.133
27339|Riede|52.967|8.950
27356|Rotenburg (Wümme)|53.120|9.424
27357|Avides Media AG|53.094|9.448
27367|Ahausen|53.117|9.236
27374|Visselhövede|52.986|9.583
27383|Scheeßel|53.167|9.483
27386|Westerwalsede|53.075|9.486
27389|Lauenbrück|53.200|9.567
27400|DMK Deutsches Milchkontor GmbH|53.280|9.309
27404|Gyhum|53.300|9.277
27412|Tarmstedt|53.231|9.113
27419|Wohnste|53.293|9.504
27432|Bremervörde|53.484|9.050
27442|Gnarrenburg|53.383|9.000
27446|Farven|53.409|9.233
27449|Kutenholz|53.481|9.321
27470|Landkreis Cuxhaven|53.862|8.697
27472|Cuxhaven|53.858|8.709
27474|Cuxhaven|53.855|8.677
27476|Cuxhaven|53.861|8.648
27478|Cuxhaven|53.819|8.664
27498|Helgoland|54.181|7.886
27499|Hamburg Neuwerk|53.917|8.500
27554|Weser-Elbe Sparkasse|53.543|8.580
27568|Bremerhaven|53.569|8.574
27570|Bremerhaven|53.529|8.591
27572|Bremerhaven|53.500|8.605
27574|Bremerhaven|53.530|8.610
27576|Bremerhaven|53.554|8.593
27578|Bremerhaven|53.589|8.598
27580|Bremerhaven|53.569|8.597
27607|Langen|53.605|8.595
27612|Loxstedt|53.467|8.650
27616|Appeln|53.434|8.784
27619|Schiffdorf|53.533|8.650
27624|Flögeln|53.595|8.827
27628|Sandstedt|53.358|8.630
27637|Nordholz|53.783|8.600
27638|Wremen|53.650|8.517
27639|Midlum|53.692|8.558
27709|Osterholzer Zeitungsverlag GmbH|53.228|8.793
27711|Osterholz-Scharmbeck|53.227|8.795
27721|Ritterhude|53.183|8.736
27726|Worpswede|53.217|8.933
27729|Hambergen|53.333|8.825
27747|Stadtverwaltung|53.047|8.628
27749|Delmenhorst|53.051|8.629
27751|Delmenhorst|53.048|8.661
27753|Delmenhorst|53.063|8.624
27755|Delmenhorst|53.028|8.639
27777|Ganderkesee|53.033|8.533
27793|Wildeshausen|52.895|8.434
27798|Hude (Oldenburg)|53.117|8.467
27801|Dötlingen|52.933|8.383
27804|Berne|53.181|8.482
27809|Lemwerder|53.167|8.617
28100|Radio Bremen|53.080|8.796
28101|Zech Management GmbH|53.088|8.785
28102|Gesundheit - Nord gGmbH|53.083|8.869
28103|wpd onshore GmbH & Co. KG|53.082|8.789
28104|EK Group GmbH|53.232|8.699
28105|AS Abrechnungsstelle für Heil- Hilfs- und Pflegeberufe AG|53.081|8.801
28107|Winit Germany GmbH|53.080|8.732
28111|Kühne & Nagel (AG & Co.) KG|53.074|8.805
28163|Landschaftliche Brandkasse Hannover Öffentliche Versicherung Bremen|53.077|8.803
28174|Eilers & Schünemann Verlag KG|53.076|8.803
28177|Klinikum Bremen-Mitte gGmbH|53.075|8.837
28178|Daimler Betriebskrankenkasse|53.060|8.904
28181|Mondelez Deutschland|53.069|8.787
28182|Paul Schrader GmbH & Co. KG|53.018|8.878
28183|AIRBUS Operations GmbH|53.054|8.798
28184|Amtsgericht Bremen|53.074|8.812
28185|hkk|53.076|8.804
28187|T + T Treuhand- und Asset Management GmbH|53.073|8.867
28188|Seghorn AG|53.070|8.868
28189|Siemens AG Zweigniederlassung Bremen|53.078|8.809
28190|Daimler AG Mercedes-Benz Werk Bremen|53.060|8.904
28192|BKK firmus|53.141|8.704
28195|Bremen|53.089|8.791
28197|Bremen|53.085|8.746
28199|Bremen|53.062|8.790
28201|Bremen|53.058|8.804
28203|Bremen|53.071|8.832
28205|Bremen|53.071|8.846
28207|Bremen|53.069|8.870
28209|Bremen|53.084|8.827
28211|Bremen|53.086|8.855
28213|Bremen|53.109|8.781
28215|Bremen|53.093|8.807
28217|Bremen|53.094|8.783
28219|Bremen|53.104|8.787
28237|Bremen|53.117|8.759
28239|Bremen|53.124|8.746
28259|Bremen|53.054|8.746
28275|BGHW Berufsgenossenschaft Handel und Warendistribution|53.083|8.807
28277|Bremen|53.109|8.781
28279|Bremen|53.048|8.838
28305|DFT Deutsche Flächen-Technik Industrieboden GmbH|53.048|8.886
28307|Bremen|53.044|8.956
28309|Bremen|53.051|8.890
28323|Mühlenbruch Stinnes GmbH & Co. KG|53.080|8.881
28325|Bremen|53.109|8.781
28327|Bremen|53.081|8.893
28329|Bremen|53.081|8.872
28335|Bremen|53.054|8.746
28353|Staats- und Universitätsbibliothek|53.112|8.851
28355|Bremen|53.100|8.903
28357|Bremen|53.118|8.895
28359|Bremen|53.100|8.875
28363|Agentur für Arbeit Bremen|53.085|8.799
28365|InBev Market Development GmbH & Co. KG|53.078|8.794
28366|HUK-Coburg|53.079|8.799
28375|Deutsche Post AG NL Filialen Zustellabrechnungscenter|53.173|8.637
28390|Deutsche Post AG Direkt Marketing Center Bremen|53.107|8.866
28700|Deutsche Post AG Niederlassung BRIEF Bremen|53.052|8.775
28717|Bremen|53.173|8.704
28719|Bremen|53.173|8.713
28751|Soller Multiservice GmbH & Co. KG|53.142|8.705
28755|Bremen|53.109|8.781
28757|Bremen|53.109|8.781
28759|Bremen|53.109|8.781
28777|Bremen|53.109|8.781
28779|Bremen|53.109|8.781
28788|Panzergrenadierbataillon 323 (PzGrenBtl 323)|53.225|8.577
28790|Schwanewede|53.232|8.541
28816|Stuhr|53.033|8.750
28832|Achim|53.014|9.026
28844|Weyhe|52.989|8.831
28855|Finanzamt Syke|52.913|8.824
28857|Syke|52.913|8.822
28865|Lilienthal|53.142|8.903
28869|Dodenhof Posthausen KG|53.063|9.173
28870|Ottersberg|53.129|9.107
28876|Oyten|53.050|9.017
28879|Grasberg|53.183|8.983
29216|Agentur für Arbeit Celle|52.634|10.082
29218|Mobil Krankenkasse|52.613|10.066
29219|Heinze GmbH|52.638|10.050
29220|Stadt Celle|52.620|10.088
29221|Celle|52.617|10.085
29223|Celle|52.633|10.084
29225|Celle|52.612|10.040
29227|Celle|52.611|10.099
29229|Celle|52.617|10.083
29270|Deutsche Post AG NL BRIEF Celle|52.642|10.104
29303|Bergen|52.808|9.964
29308|Winsen (Aller)|52.684|9.909
29313|Hambühren|52.633|9.983
29320|Hermannsburg|52.833|10.090
29323|Wietze|52.650|9.833
29328|Faßberg|52.900|10.167
29331|Lachendorf|52.617|10.250
29336|Nienhagen|52.557|10.102
29339|Wathlingen|52.537|10.151
29342|Wienhausen|52.580|10.189
29345|Unterlüß|52.835|10.297
29348|Scharnhorst|52.726|10.259
29351|Eldingen|52.683|10.333
29352|Adelheidsdorf|52.564|10.060
29353|Ahnsbeck|52.611|10.285
29355|Beedenbostel|52.643|10.259
29356|Bröckel|52.516|10.215
29358|Eicklingen|52.550|10.184
29359|Habighorst|52.709|10.227
29361|Höfer|52.683|10.250
29362|Hohne|52.587|10.376
29364|Langlingen|52.556|10.283
29365|Sprakensehl|52.767|10.492
29367|Steinhorst|52.683|10.400
29369|Ummern|52.591|10.432
29377|Butting|52.665|10.684
29378|Wittingen|52.728|10.739
29379|Wittingen|52.733|10.717
29386|Hankensbüttel|52.733|10.597
29389|Bad Bodenteich|52.833|10.683
29392|Wesendorf|52.600|10.533
29393|Groß Oesingen|52.648|10.464
29394|Lüder|52.809|10.666
29396|Schönewörde|52.633|10.633
29399|Wahrenholz|52.617|10.600
29410|Salzwedel|52.852|11.193
29413|Gieseritz|52.800|10.964
29416|Mechau|52.794|11.261
29439|Lüchow|52.968|11.154
29451|Dannenberg (Elbe) Prisser|53.092|11.106
29456|Hitzacker|53.152|11.001
29459|Clenze Gistenbeck|52.952|10.947
29462|Wustrow|52.924|11.129
29465|Schnega Solkau|52.891|10.875
29468|Bergen (Dumme) Belau|52.890|10.943
29471|Gartow Rucksmoor|53.020|11.451
29472|Damnatz|53.142|11.174
29473|Göhrde Metzingen|53.128|10.942
29475|Gorleben|53.048|11.357
29476|Gusborn|53.077|11.198
29478|Höhbeck Brünkendorf|53.057|11.436
29479|Jameln Platenlaase|53.043|11.034
29481|Karwitz Karwitz|53.086|11.013
29482|Küsten Tolstefanz|53.012|11.032
29484|Langendorf|53.101|11.256
29485|Lemgow|52.917|11.333
29487|Luckau|52.928|11.049
29488|Lübbow|52.912|11.181
29490|Neu Darchau|53.229|10.885
29491|Prezelle|52.967|11.400
29493|Schnackenburg|53.037|11.565
29494|Trebel|53.000|11.317
29496|Waddeweitz Bischof|52.996|10.963
29497|Woltersdorf|52.950|11.217
29499|Zernien|53.069|10.883
29523|Finanzamt Uelzen|52.965|10.558
29525|Uelzen|52.966|10.561
29549|Bad Bevensen|53.079|10.581
29553|Bienenbüttel|53.142|10.487
29556|Suderburg|52.896|10.451
29559|Wrestedt|52.904|10.575
29562|Suhlendorf|52.933|10.767
29565|Wriedel|53.031|10.299
29568|Wieren|52.885|10.659
29571|Rosche|52.987|10.752
29574|Ebstorf|53.028|10.418
29575|Altenmedingen|53.130|10.602
29576|Barum|53.050|10.517
29578|Eimke|52.966|10.313
29579|Emmendorf|53.020|10.565
29581|Gerdau|52.967|10.417
29582|Hanstedt I|53.050|10.367
29584|Himbergen|53.094|10.729
29585|Jelmstorf|53.101|10.522
29587|Natendorf|53.080|10.470
29588|Oetzen|53.019|10.676
29590|Rätzlingen|52.976|10.675
29591|Römstedt|53.100|10.650
29593|Schwienau|53.006|10.445
29594|Soltendieck|52.874|10.762
29596|Stadensen|52.876|10.556
29597|Stoetze|53.067|10.783
29599|Weste|53.059|10.703
29611|hagebau Österreich GmbH & CO. KG|52.965|9.856
29612|hagebau Handelsgesellschaft f. Baustoffe GmbH & Co. KG Abt. Belegvorbereitung|52.965|9.856
29614|Soltau|52.986|9.843
29633|Munster|52.986|10.088
29640|Schneverdingen|53.117|9.795
29643|Neuenkirchen|53.033|9.706
29646|Bispingen|53.083|9.998
29649|Wietzendorf|52.917|9.983
29664|Walsrode|52.861|9.593
29683|Fallingbostel|52.850|9.688
29690|Gilten|52.685|9.630
29693|Hodenhagen|52.765|9.595
29699|Bomlitz|52.900|9.650
30125|KKH Kaufmännische Krankenkasse Hauptverwaltung|52.371|9.806
30126|Commerzbank AG|52.375|9.743
30127|H./G./K. Hotel- und Gastronomie-Kauf eG|52.382|9.754
30130|Schlütersche Verlagsgesellschaft mbH & Co.KG|52.371|9.765
30131|Familienkasse Niedersachsen-Bremen|52.416|9.733
30132|Berufsgenossenschaft Verkehrswirtschaft Post-Logistik, Telekommunikation|52.390|9.755
30133|VHV Allgemeine Kautionsversicherung|52.401|9.766
30134|Energie-BKK|52.419|9.826
30135|Deutsche Apotheker und Ärztebank e.G Zentrales Service Zentrum|52.416|9.733
30138|VHV Vereinigte Hannoversche Versicherung|52.401|9.766
30139|Deutsche Postbank AG Niederlassung Hannover|52.379|9.733
30140|Versicherungsgruppe Hannover Landschaft. Brandkasse Provinzial Lebensvers.|52.370|9.745
30141|Berufsgenossenschaft der Bauwirtschaft Bezirksverwaltung Hannover (BG Bau)|52.332|9.775
30142|AOK Die Gesundheitskasse für Niedersachsen Regionaldirektion|52.371|9.769
30144|KKH Kaufmännische Krankenkasse Hauptverwaltung|52.371|9.806
30145|Deutsche Telekom AG Niederlassung Hannover|52.334|9.779
30146|Allianz Lebensversicherungs-AG|52.377|9.726
30147|Agentur für Arbeit Hannover|52.375|9.728
30148|Verlagsgesellschaft Madsack GmbH & Co.|52.350|9.803
30149|Niedersächsisches Landesamt für Bezüge und Versorgung (NLBV)|52.363|9.722
30151|NORD/LB|52.368|9.742
30152|R+V Versicherung|52.400|9.737
30153|Sparda Bank Hannover eG|52.375|9.742
30154|GE Money Bank GmbH|52.421|9.733
30156|Sozialversicherung für Landwirtschaft Forsten und Gartenbau|52.355|9.760
30157|Aktivbank AG Zentralregulierung|52.166|9.992
30159|Hannover|52.374|9.737
30161|Hannover|52.387|9.746
30163|Hannover|52.394|9.748
30165|Hannover|52.401|9.722
30167|Hannover|52.391|9.708
30169|Hannover|52.363|9.748
30171|Hannover|52.370|9.752
30173|Hannover|52.359|9.756
30175|Hannover|52.367|9.717
30177|Hannover|52.397|9.771
30179|Hannover|52.414|9.754
30417|VB Autobatterie GmbH|52.416|9.639
30419|Hannover|52.414|9.660
30449|Hannover|52.368|9.708
30451|Hannover|52.375|9.709
30453|Hannover|52.367|9.681
30455|Hannover|52.357|9.671
30457|Hannover|52.329|9.700
30459|Hannover|52.343|9.715
30517|MDKN Medizinischer Dienst der Krankenversicherung Niedersachsen|52.328|9.778
30519|Hannover|52.340|9.774
30521|Hannover|52.367|9.717
30539|Hannover|52.339|9.829
30559|Hannover|52.361|9.834
30619|Mecklenburgische Versicherungs- Gesellschaften|52.378|9.807
30620|TUI Deutschland GmbH|52.371|9.805
30621|Concordia Versicherungsgruppe|52.371|9.806
30622|Hannoversche-Consult GmbH|52.401|9.766
30623|Medizinische Hochschule Hannover|52.384|9.806
30625|Hannover|52.380|9.807
30627|Hannover|52.367|9.717
30629|Hannover|52.389|9.850
30645|Itsc GmbH|52.383|9.810
30647|HDI AG|52.411|9.818
30655|Hannover|52.403|9.794
30657|Hannover|52.426|9.792
30659|Hannover|52.410|9.808
30669|Hannover|52.367|9.717
30684|Berufsgenossenschaft Rohstoffe u. chemische Industrie, Scanzentrum|52.332|9.775
30686|E.ON Real Estate GmbH|51.516|7.462
30689|Agentur für Arbeit Hannover|52.375|9.728
30690|Deutsche Post AG Niederlassung BRIEF Hannover|52.259|9.781
30691|HUK-Coburg|52.377|9.729
30692|Deutsche Post AG (DMC) Direkt Marketing Center Hannover|52.422|9.830
30700|Deutsche Post AG Niederlassung Produktion Paket|52.357|9.875
30820|Heycom|52.419|9.574
30821|SAZ Services GmbH|52.420|9.575
30823|Garbsen|52.418|9.602
30826|Garbsen|52.476|9.536
30827|Garbsen|52.435|9.611
30851|Langenhagen|52.438|9.743
30853|Langenhagen|52.451|9.749
30855|Langenhagen|52.440|9.665
30875|Deutsche Rentenversicherung Braunschweig-Hannover|52.300|9.822
30876|Siemens AG Zweigniederlassung Hannover|52.286|9.821
30880|Laatzen|52.315|9.797
30890|Barsinghausen|52.300|9.450
30900|Wedemark|52.541|9.743
30916|Isernhagen|52.433|9.850
30926|Seelze|52.396|9.597
30938|Burgwedel|52.503|9.860
30952|Ronnenberg|52.319|9.655
30966|Hemmingen|52.314|9.724
30974|Wennigsen|52.274|9.573
30982|Pattensen|52.264|9.764
30988|Robert-Koch-Krankenhaus|52.304|9.598
30989|Gehrden|52.314|9.600
31007|Stadtverwaltung Stadt Elze|52.119|9.736
31008|Elze|52.123|9.736
31020|Salzhemmendorf|52.089|9.631
31028|Gronau (Leine)|52.083|9.783
31029|Banteln|52.067|9.750
31032|Betheln|52.114|9.794
31033|Brüggen|52.042|9.774
31036|Eime|52.075|9.721
31039|Rheden|52.058|9.787
31061|Alfeld (Leine)|51.988|9.817
31073|Delligsen|51.941|9.803
31079|Almstedt|52.050|9.917
31084|Freden (Leine)|51.933|9.900
31085|Everode|51.950|9.917
31088|Winzenburg|51.933|9.933
31089|Duingen|52.005|9.696
31091|Coppengrave|51.983|9.733
31093|Hoyershausen|52.019|9.754
31094|Marienhagen|52.037|9.687
31096|Weenzen|52.033|9.667
31097|Harbarnsen|51.983|9.967
31099|Woltershausen|51.983|9.950
31120|Niedersächsisches Landesamt für Soziales Jugend und Familie|52.150|9.947
31121|Agentur für Arbeit Hildesheim|52.159|9.958
31129|Niedersächsisches Landesamt für Soziales Jugend und Familie|52.150|9.947
31130|Sparkasse Hildesheim Goslar Peine|52.153|9.952
31131|fwd: Servicegesellschaft mbH|52.166|9.992
31132|Landkreis Hildesheim|52.131|9.922
31134|Hildesheim|52.153|9.956
31135|Hildesheim|52.165|9.977
31137|Hildesheim|52.160|9.933
31139|Hildesheim|52.141|9.941
31141|Hildesheim|52.135|9.971
31157|Sarstedt|52.235|9.854
31162|Bad Salzdetfurth|52.058|10.006
31167|Bockenem|52.010|10.132
31171|Nordstemmen|52.162|9.784
31174|Schellerten|52.185|10.102
31177|Harsum|52.210|9.965
31180|Giesen|52.197|9.899
31185|Söhlde|52.189|10.232
31188|Holle|52.087|10.160
31191|Algermissen|52.253|9.969
31195|Lamspringe|51.972|10.030
31196|Sehlem|52.012|9.976
31199|Diekholzen|52.096|9.919
31221|Peiner Umformtechnik GmbH|52.325|10.241
31224|Peine|52.323|10.231
31226|Peine|52.314|10.234
31228|Peine|52.340|10.249
31234|Edemissen|52.387|10.261
31241|Ilsede|52.263|10.199
31246|Lahstedt|52.250|10.217
31249|Hohenhameln|52.258|10.064
31272|Miele & Cie. KG|52.361|9.994
31273|BKK exklusiv|52.389|9.966
31275|Lehrte|52.372|9.979
31300|Stadt Burgdorf|52.445|10.004
31303|Burgdorf|52.446|10.006
31311|Uetze|52.471|10.158
31319|Sehnde|52.314|9.968
31513|AKZO NOBEL Deco GmbH|52.419|9.442
31515|Wunstorf|52.424|9.436
31533|Amtsgericht Neustadt am Rübenberge|52.503|9.461
31535|Neustadt am Rübenberge|52.505|9.459
31536|Schneeren|52.510|9.307
31542|Bad Nenndorf Riepen|52.339|9.379
31547|Rehburg-Loccum|52.451|9.207
31552|Rodenberg Rodenberg|52.306|9.329
31553|Sachsenhagen Sachsenhagen|52.398|9.280
31555|Suthfeld|52.357|9.388
31556|Wölpinghausen Schmalenbruch-Windhorn|52.419|9.257
31558|Hagenburg|52.434|9.325
31559|Haste|52.369|9.372
31577|Landkreis Nienburg/Weser|52.640|9.204
31582|Nienburg (Weser) Langendamm|52.654|9.236
31592|Stolzenau Hibben|52.514|9.030
31595|Steyerberg Steyerberg|52.577|9.000
31600|Uchte|52.500|8.909
31603|Diepenau|52.419|8.718
31604|Raddestorf|52.450|8.967
31606|Warmsen|52.457|8.850
31608|Marklohe|52.669|9.142
31609|Balge|52.717|9.167
31613|Wietzen|52.717|9.083
31618|Liebenau|52.604|9.097
31619|Binnen|52.617|9.133
31621|Pennigsehl|52.642|9.026
31622|Heemsen Heemsen|52.713|9.273
31623|Drakenburg|52.687|9.211
31626|Haßbergen|52.733|9.233
31627|Rohrsen|52.710|9.232
31628|Landesbergen|52.546|9.125
31629|Estorf|52.589|9.142
31632|Husum|52.567|9.250
31633|Leese|52.500|9.117
31634|Steimbke Wenden|52.655|9.391
31636|Linsburg|52.593|9.303
31637|Rodewald|52.666|9.482
31638|Stöckse|52.641|9.340
31653|AOK - Die Gesundheitskasse für Nieder- sachsen Regionaldirektion Stadthagen|52.322|9.202
31655|Stadthagen Wendthagen-Ehlen|52.317|9.233
31673|Neschen Coating GmbH|52.261|9.050
31675|Bückeburg Müsingen|52.282|9.061
31681|BKK 24|52.279|9.147
31682|ITT Bornemann GmbH|52.274|9.123
31683|Obernkirchen Röhrkasten|52.266|9.120
31688|Nienstädt Liekwegen|52.292|9.167
31691|Helpsen Helpsen|52.302|9.107
31693|Hespe Hespe-Hiddensen|52.326|9.107
31698|Lindhorst Lindhorst|52.358|9.284
31699|Beckedorf|52.350|9.317
31700|Heuerßen Kobbensen|52.330|9.279
31702|Lüdersfeld Lüdersfeld|52.358|9.251
31707|Heeßen|52.237|9.097
31708|Ahnsen|52.255|9.101
31710|Buchholz|52.227|9.128
31711|Luhden Luhden|52.225|9.093
31712|Niedernwöhren|52.352|9.148
31714|Lauenhagen Hülshagen|52.357|9.209
31715|Meerbeck|52.341|9.140
31717|Nordsehl|52.350|9.183
31718|Pollhagen|52.385|9.188
31719|Wiedensahl|52.384|9.120
31735|Wesergold Getränkeindustrie GmbH & Co.KG|52.191|9.086
31737|Rinteln Uchtorf|52.172|9.120
31749|Auetal Rolfshagen|52.236|9.247
31774|Postbank eine Niederlassung der Deutsche Bank AG|50.719|7.117
31778|Deutsche Postbank Kreditservice Rate|52.107|9.395
31779|DSL-Bank|52.107|9.395
31780|Agentur für Arbeit Hameln|52.110|9.359
31781|BHW Bausparkasse AG|52.107|9.395
31783|Partnerschaftspraxis für Laboratoriumsmedizin|52.105|9.359
31784|BonusCard Hameln GmbH|52.104|9.360
31785|Hameln|52.104|9.368
31787|Hameln|52.115|9.339
31789|Hameln|52.099|9.395
31810|Bathildiskrankenhaus Bad Pyrmont|51.989|9.257
31812|Bad Pyrmont|51.986|9.252
31829|Premiere Fernsehen GmbH & Co KG Aktion SC|48.192|11.649
31830|Bertelsmann Marketing Service Bertelsmann Direkt Marketing Fabrik GmbH|52.211|9.560
31832|Springe|52.208|9.554
31840|Hessisch Oldendorf|52.173|9.249
31848|Bad Münder am Deister|52.196|9.464
31855|Aerzen|52.050|9.259
31860|Emmerthal|52.045|9.400
31863|Coppenbrügge|52.118|9.549
31867|Hülsede Hülsede|52.260|9.371
31868|Ottenstein|51.947|9.407
32042|Agentur für Arbeit Herford|52.122|8.675
32044|Gustav Ernstmeier GmbH & Co. KG|52.123|8.668
32045|MEYLIP Nahrungsmittel GmbH|52.119|8.670
32046|Poggenpohl Möbelwerke GmbH|52.121|8.668
32049|Herford|52.134|8.696
32051|Herford|52.127|8.643
32052|Herford|52.100|8.672
32058|E.ON Westfalen Weser AG|52.080|8.620
32061|Deutsche Post AG Niederlassung BRIEF Herford|52.080|8.620
32102|Stadt Bad Salzuflen|52.079|8.751
32105|Bad Salzuflen|52.081|8.751
32107|Bad Salzuflen|52.061|8.734
32108|Bad Salzuflen|52.069|8.760
32120|Hiddenhausen|52.167|8.617
32130|Enger|52.141|8.558
32139|Spenge|52.140|8.485
32255|Amtsgericht Bünde|52.196|8.586
32257|Bünde|52.198|8.586
32278|Kirchlengern|52.200|8.633
32289|Rödinghausen|52.250|8.483
32310|Stadt Lübbecke|52.303|8.614
32312|Lübbecke|52.307|8.614
32337|adp Merkur GmbH|52.373|8.632
32339|Espelkamp|52.383|8.621
32351|Stemwede|52.417|8.450
32361|Preußisch Oldendorf|52.341|8.525
32369|Rahden|52.434|8.613
32419|Knoll AG Werk Minden|52.303|8.952
32420|Melitta Professional Coffee Solutions GmbH & Co KG|52.291|8.912
32421|Stadtverwaltung|52.289|8.911
32423|Minden|52.287|8.924
32425|Minden|52.283|8.917
32427|Minden|52.295|8.898
32429|Minden|52.283|8.917
32455|Porta Möbel|52.238|8.922
32457|Porta Westfalica|52.230|8.916
32469|Petershagen|52.375|8.965
32479|Hille|52.333|8.750
32543|Zweckverband Krankenhaus B.O. Mühlenkreisklinik|52.202|8.797
32545|Bad Oeynhausen|52.192|8.809
32547|Bad Oeynhausen|52.206|8.811
32549|Bad Oeynhausen|52.247|8.786
32582|SieMatic Möbelwerke GmbH & Co.|52.200|8.726
32584|Löhne|52.188|8.692
32602|Vlotho|52.139|8.781
32609|Hüllhorst|52.283|8.667
32655|Klinikum Lippe Lemgo GmbH|52.028|8.902
32657|Lemgo|52.028|8.899
32676|Lügde|51.958|9.247
32683|Barntrup|51.990|9.116
32689|Kalletal|52.122|8.960
32694|Dörentrup|52.041|9.003
32699|Extertal|52.067|9.116
32750|Landesamt für Finanzen Scanstelle|51.933|8.882
32753|Agentur für Arbeit Detmold|51.943|8.863
32754|Kreis Lippe Der Landrat|51.938|8.875
32756|Detmold|51.936|8.878
32758|Detmold|51.951|8.866
32760|Detmold|51.861|8.864
32791|Lage|51.992|8.793
32805|Horn-Bad Meinberg|51.886|8.962
32816|Schieder-Schwalenberg|51.877|9.195
32823|Phoenix Contact GmbH & Co. KG|51.935|9.105
32825|Blomberg|51.968|9.047
32832|Augustdorf|51.909|8.732
32839|Steinheim|51.871|9.091
33014|Bad Driburg|51.733|9.020
33034|Brakel|51.718|9.186
33039|Nieheim|51.805|9.113
33093|Stadt Paderborn|51.718|8.753
33094|Sinitec Service für Informationssysteme|51.723|8.718
33095|Finanzamt Paderborn|51.718|8.741
33096|Agentur für Arbeit Paderborn|51.714|8.741
33098|Paderborn|51.714|8.755
33100|Paderborn|51.727|8.771
33102|Paderborn|51.717|8.742
33104|Paderborn|51.757|8.730
33106|Paderborn|51.733|8.688
33129|Delbrück|51.780|8.484
33142|Büren|51.551|8.560
33154|Salzkotten|51.672|8.601
33161|Hövelhof|51.817|8.650
33165|Lichtenau|51.617|8.897
33175|Bad Lippspringe|51.783|8.817
33178|Borchen|51.668|8.723
33181|Bad Wünnenberg|51.521|8.696
33184|Altenbeken|51.764|8.942
33189|Schlangen|51.810|8.846
33311|Gütersloh|51.900|8.384
33324|INFOKOM Gütersloh|51.905|8.349
33325|Miele|51.911|8.397
33326|Amtsgericht|51.904|8.383
33330|Gütersloh|51.907|8.377
33332|Gütersloh|51.901|8.384
33334|Gütersloh|51.944|8.428
33335|Gütersloh|51.932|8.460
33372|Amtsgericht|51.841|8.303
33373|Kreissparkasse Halle-Wiedenbrück|51.838|8.304
33374|Musterring International Josef Höner GmbH & Co. KG|51.850|8.278
33375|Simonswerk GmbH|51.850|8.300
33378|Rheda-Wiedenbrück|51.850|8.300
33393|Stadt Rietberg|51.808|8.428
33394|Lear Corporation GmbH|51.841|8.438
33395|Röhr-Bush GmbH & Co. KG|51.736|8.381
33397|Rietberg|51.809|8.428
33411|Alulux GmbH|51.877|8.471
33413|Lexware Service Center|51.885|8.444
33414|Gesundheitsinitiative DAK|51.885|8.444
33415|Verl|51.883|8.517
33426|Eberhard Warzecha Rechtsanwalt|51.960|8.223
33428|Harsewinkel|51.962|8.228
33441|HOMAG Bohrsysteme GmbH|51.884|8.220
33442|Herzebrock-Clarholz|51.900|8.217
33449|Langenberg|51.772|8.318
33519|Bielefeld|52.033|8.533
33547|Polarfrost Nahrungsmittel GmbH|52.016|8.521
33583|HUK-Coburg|52.016|8.523
33584|Deutsche Post AG Direkt Marketing Center Bielefeld|52.081|8.499
33591|Agentur für Arbeit Bielefeld|52.025|8.543
33594|Hauptzollamt|52.028|8.536
33595|Staatsanwaltschaft Bielefeld|52.019|8.533
33596|Staatliches Gewerbeaufsichtsamt|52.020|8.542
33597|Stadt Bielefeld|52.022|8.535
33598|Cornelsen Verlagskontor GmbH|52.042|8.585
33600|Westfälische Diakonissenanstalt Sarepta|52.011|8.524
33602|Bielefeld|52.025|8.533
33604|Bielefeld|52.011|8.549
33605|Bielefeld|52.001|8.574
33607|Bielefeld|52.028|8.576
33609|Bielefeld|52.034|8.555
33611|Bielefeld|52.048|8.549
33613|Bielefeld|52.044|8.523
33615|Bielefeld|52.031|8.513
33617|Bielefeld|52.012|8.520
33619|Bielefeld|52.033|8.533
33644|BKK Gildemeister Seidensticker|51.980|8.478
33645|Möller Werke GmbH|51.988|8.483
33647|Bielefeld|51.990|8.511
33649|Bielefeld|51.974|8.469
33659|Bielefeld|51.969|8.552
33687|CEV Handelsimmobilien Holding GmbH|51.942|8.598
33689|Bielefeld|51.950|8.579
33699|Bielefeld|52.033|8.533
33719|Bielefeld|52.011|8.593
33729|Bielefeld|52.071|8.600
33739|Bielefeld|52.033|8.533
33756|Gemeindeverwaltung|51.896|8.633
33758|Schloß Holte-Stukenbrock|51.900|8.617
33769|Nagel-Group Logistics SE|52.042|8.149
33775|Versmold|52.040|8.153
33788|Amtsgericht Halle|52.048|8.374
33790|Halle|52.060|8.361
33801|Hanke & Seidel GmbH & Co. KG|52.018|8.423
33803|Steinhagen|52.000|8.400
33813|Oerlinghausen|51.955|8.662
33818|Leopoldshöhe|52.013|8.698
33824|Werther|52.078|8.418
33829|Borgholzhausen|52.103|8.302
34105|Sozialversicherung für Landwirtschaft Forsten und Gartenbau (SVLFG)|51.300|9.481
34106|Landesbetrieb Hessisches Landeslabor|51.305|9.432
34108|Versicherer im Raum der Kirchen Bruderhilfe Pax Familienfürsorge|51.318|9.476
34109|Universität Kassel|51.323|9.508
34110|Regierungspräsidium Kassel Zentrale Bußgeldstelle, Dezernat 44|51.318|9.499
34111|Deutsche Telekom AG Niederlassung Kassel|51.313|9.488
34112|R. & V. Versicherung|51.316|9.490
34113|Bode - Die Tür GmbH|51.310|9.532
34114|Techniker Krankenkasse TKK|51.313|9.442
34115|Deutsche Post AG Niederlassung BRIEF Kassel|51.275|9.510
34117|Kassel|51.317|9.491
34119|Kassel|51.315|9.465
34121|Kassel|51.306|9.465
34123|Kassel|51.299|9.530
34125|Kassel|51.319|9.516
34127|Kassel|51.336|9.491
34128|Kassel|51.336|9.446
34130|Kassel|51.325|9.447
34131|Kassel|51.317|9.423
34132|Kassel|51.317|9.500
34134|Kassel|51.288|9.470
34195|Agentur für Arbeit Kassel|51.336|9.481
34196|Familienkasse Hessen|51.315|9.493
34197|HUK-Coburg|51.314|9.486
34198|Deutsche Post AG Direkt Marketing Center|51.276|9.507
34209|B. Braun Melsungen AG|51.131|9.551
34212|Melsungen|51.130|9.552
34219|Volkswagen AG Werk Kassel|51.261|9.434
34225|Baunatal|51.252|9.408
34233|Fuldatal|51.348|9.526
34246|Vellmar|51.358|9.480
34253|Lohfelden|51.267|9.533
34260|Kaufungen|51.281|9.619
34265|SMA Solar Technology AG|51.316|9.541
34266|Niestetal|51.308|9.567
34270|Schauenburg|51.286|9.272
34277|Fuldabrück|51.267|9.483
34281|Gudensberg|51.177|9.367
34286|Spangenberg|51.116|9.663
34289|Zierenberg|51.370|9.302
34292|Ahnatal|51.350|9.383
34295|Edermünde|51.212|9.421
34298|Helsa|51.260|9.689
34302|Guxhagen|51.200|9.483
34305|Niedenstein|51.233|9.310
34308|Bad Emstal|51.233|9.250
34311|Naumburg|51.248|9.166
34314|Espenau|51.397|9.470
34317|Habichtswald|51.328|9.339
34320|Söhrewald|51.206|9.578
34323|Malsfeld|51.091|9.539
34326|Morschen|51.050|9.600
34327|Körle|51.167|9.517
34329|Nieste|51.317|9.667
34346|Hannoversch Münden|51.415|9.650
34355|Staufenberg|51.350|9.633
34359|Reinhardshagen|51.492|9.608
34369|Hofgeismar|51.496|9.385
34376|Immenhausen|51.443|9.523
34379|Calden|51.409|9.402
34385|Bad Karlshafen|51.643|9.455
34388|Trendelburg|51.574|9.421
34393|Grebenstein|51.447|9.412
34396|Liebenau|51.497|9.282
34399|Oberweser|51.583|9.567
34414|Warburg|51.490|9.146
34431|Marsberg|51.462|8.850
34434|Borgentreich|51.569|9.241
34439|Willebadessen|51.626|9.037
34454|Bad Arolsen|51.380|9.014
34466|Wolfhagen|51.326|9.170
34471|Volkmarsen|51.409|9.118
34474|Diemelstadt|51.488|9.008
34477|Twistetal|51.321|8.955
34479|Breuna|51.416|9.185
34494|Agentur für Arbeit Korbach|51.273|8.863
34495|Deutsche Post AG Zustellstützpunkt Korbach|51.274|8.870
34497|Korbach|51.276|8.873
34508|Willingen (Upland)|51.300|8.617
34513|Waldeck|51.206|9.063
34516|Vöhl|51.181|8.888
34519|Diemelsee|51.367|8.800
34535|Rheumaklinik der LVA Oldenburg-Bremen|51.118|9.109
34537|Bad Wildungen|51.120|9.125
34549|Edertal|51.159|9.092
34558|Amtsgericht|51.133|9.280
34560|Fritzlar|51.132|9.276
34574|Schwalm-Eder-Kreis|51.030|9.405
34576|Homberg (Efze)|51.033|9.400
34582|Borken|51.064|9.220
34587|Felsberg|51.138|9.421
34590|Wabern|51.100|9.350
34593|Knüllwald|50.977|9.486
34596|Bad Zwesten|51.050|9.183
34599|Neuental|51.000|9.217
34613|Schwalmstadt|50.933|9.217
34621|Frielendorf|50.971|9.323
34626|Neukirchen|50.869|9.347
34628|Willingshausen|50.850|9.200
34630|Gilserberg|50.950|9.067
34632|Jesberg|51.000|9.150
34633|Ottrau|50.806|9.386
34637|Schrecksbach|50.833|9.283
34639|Schwarzenborn|50.910|9.447
35031|Deutsche Post AG SNL Kundentelefon Briefermittlungsstelle Marburg|50.822|8.771
35032|Philipps-Universität|50.810|8.774
35034|Landkreis Marburg KreisJobCenter|50.816|8.772
35035|Stadtverwaltung|50.809|8.771
35036|Agentur für Arbeit Marburg|50.825|8.770
35037|Marburg|50.803|8.762
35039|Marburg|50.810|8.777
35041|Marburg|50.816|8.751
35043|Marburg|50.776|8.764
35066|Frankenberg (Eder)|51.059|8.783
35075|Gladenbach|50.769|8.581
35080|Bad Endbach|50.750|8.500
35083|Wetter|50.903|8.724
35085|Ebsdorfergrund|50.726|8.857
35088|Battenberg (Eder)|51.014|8.647
35091|Cölbe|50.851|8.781
35094|Lahntal|50.862|8.698
35096|Weimar|50.754|8.696
35099|Burgwald|51.000|8.750
35102|Lohra|50.733|8.633
35104|Lichtenfels|51.158|8.796
35107|Viessmann Werke GmbH & Co KG|51.030|8.687
35108|Allendorf (Eder) Osterfeld|51.033|8.679
35110|Frankenau|51.093|8.934
35112|Fronhausen|50.700|8.700
35114|Haina (Kloster)|51.028|8.967
35116|Hatzfeld (Eder)|51.011|8.587
35117|Münchhausen|50.961|8.718
35119|Rosenthal|50.974|8.867
35216|Biedenkopf|50.911|8.530
35232|Dautphetal|50.842|8.554
35236|Breidenbach|50.887|8.457
35239|Steffenberg|50.850|8.483
35260|Stadtallendorf|50.823|9.013
35274|Kirchhain|50.827|8.928
35279|Neustadt (Hessen)|50.850|9.117
35282|Rauschenberg|50.883|8.919
35285|Gemünden (Wohra)|50.967|8.967
35287|Amöneburg|50.796|8.923
35288|Wohratal|50.938|8.933
35305|Grünberg|50.594|8.959
35315|Homberg (Ohm)|50.733|9.000
35321|Laubach|50.542|8.990
35325|Mücke|50.628|9.055
35327|Ulrichstein|50.575|9.193
35329|Gemünden (Felda)|50.700|9.050
35383|PASCOE Service GmbH|50.574|8.686
35384|Agentur für Arbeit Gießen|50.590|8.677
35385|Klinikum der JLU|50.577|8.665
35386|Deutsche Post AG Zustellstützpunkt Gießen|50.581|8.666
35387|Industrie- und Handelskammer Gießen|50.589|8.679
35388|HUK-Coburg|50.586|8.676
35390|Gießen|50.585|8.674
35392|Gießen|50.567|8.654
35394|Gießen|50.575|8.713
35396|Gießen|50.617|8.704
35398|Gießen|50.583|8.650
35402|Deutsche Post AG Niederlassung BRIEF Gießen|50.492|8.648
35410|Hungen|50.474|8.893
35415|Pohlheim|50.517|8.700
35418|Buseck|50.615|8.783
35423|Lich|50.521|8.816
35428|Langgöns|50.500|8.667
35435|Wettenberg|50.617|8.650
35440|Linden|50.537|8.650
35444|Biebertal|50.618|8.602
35447|Reiskirchen|50.600|8.833
35452|Heuchelheim|50.583|8.633
35457|Lollar|50.647|8.705
35460|Staufenberg|50.662|8.732
35463|Fernwald|50.550|8.783
35466|Rabenau|50.678|8.864
35469|Allendorf (Lumda)|50.683|8.833
35508|Kantar Deutschland GmbH|48.145|11.485
35509|Firma Hess Natur Textilien GmbH|50.430|8.689
35510|Butzbach|50.434|8.671
35516|Münzenberg|50.456|8.729
35519|Rockenberg|50.431|8.737
35573|Deutsche Angestellten Krankenkasse|50.556|8.497
35574|DAK-Gesundheit|50.551|8.499
35576|Wetzlar|50.566|8.525
35578|Wetzlar|50.545|8.505
35579|Wetzlar|50.550|8.500
35580|Wetzlar|50.550|8.500
35581|Wetzlar|50.550|8.500
35582|Wetzlar|50.550|8.500
35583|Wetzlar|50.550|8.500
35584|Wetzlar|50.550|8.500
35585|Wetzlar|50.550|8.500
35586|Wetzlar|50.550|8.500
35606|Solms|50.536|8.407
35614|Aßlar|50.592|8.463
35619|Braunfels Philippstein|50.503|8.389
35625|Hüttenberg|50.521|8.576
35630|Ehringshausen|50.600|8.383
35633|Lahnau|50.583|8.567
35638|Leun|50.551|8.358
35641|Schöffengrund|50.493|8.472
35644|Hohenahr|50.669|8.490
35647|Waldsolms|50.417|8.517
35649|Bischoffen|50.700|8.450
35683|Dillenburg|50.737|8.287
35684|Dillenburg|50.733|8.283
35685|Dillenburg|50.733|8.283
35686|Dillenburg|50.733|8.283
35687|Dillenburg|50.733|8.283
35688|Dillenburg|50.733|8.283
35689|Dillenburg|50.733|8.283
35690|Dillenburg|50.733|8.283
35708|Haiger|50.742|8.208
35713|Eschenburg|50.808|8.358
35716|Dietzhölztal|50.833|8.317
35719|Angelburg|50.806|8.416
35745|Herborn|50.681|8.304
35753|Greifenstein|50.617|8.300
35756|Mittenaar|50.700|8.383
35759|Driedorf|50.633|8.183
35764|Sinn|50.650|8.333
35767|Breitscheid|50.685|8.191
35768|Siegbach|50.739|8.418
35779|Finanzamt|50.487|8.265
35781|Weilburg|50.484|8.262
35789|Weilmünster|50.431|8.377
35792|Löhnberg|50.513|8.272
35794|Mengerskirchen|50.564|8.155
35796|Weinbach|50.438|8.291
35799|Merenberg|50.507|8.192
36028|Agentur für Arbeit Fulda|50.548|9.676
36030|Adecco Personaldienstleistungen GmbH|50.552|9.672
36035|Karstadt AG|50.548|9.681
36036|Schwenninger BKK|50.546|9.674
36037|Fulda|50.552|9.683
36039|Fulda|50.573|9.682
36041|Fulda|50.557|9.643
36043|Fulda|50.535|9.692
36047|Deutsche Post AG Niederlassung BRIEF Fulda|50.483|9.717
36084|Amtsgericht|50.675|9.765
36085|Oberlandesgericht Frankfurt am Main Sozialabteilung Hünfeld|50.673|9.766
36086|Regierungspräsidium Kassel Dezernat 13.2 Beihilfen /Hünfeld|50.670|9.765
36088|Hünfeld|50.680|9.767
36093|Künzell|50.544|9.718
36100|Petersberg|50.562|9.713
36103|Flieden|50.424|9.567
36110|Schlitz|50.674|9.561
36115|Ehrenberg|50.516|9.996
36119|Neuhof|50.453|9.617
36124|Eichenzell|50.495|9.697
36129|Gersfeld|50.451|9.914
36132|Eiterfeld|50.767|9.800
36137|Großenlüder|50.593|9.542
36142|Tann|50.643|10.024
36145|Hofbieber|50.586|9.835
36148|Kalbach|50.404|9.683
36151|Burghaun|50.697|9.725
36154|Hosenfeld|50.505|9.480
36157|Ebersburg|50.455|9.786
36160|Dipperz|50.543|9.796
36163|Poppenhausen|50.488|9.868
36166|Haunetal|50.767|9.667
36167|Nüsttal|50.633|9.850
36169|Rasdorf|50.717|9.900
36179|Bebra|50.974|9.796
36199|Rotenburg an der Fulda|50.996|9.728
36205|Sontra|51.072|9.936
36208|Wildeck|50.950|9.983
36211|Alheim|51.033|9.667
36214|Nentershausen|51.017|9.933
36217|Ronshausen|50.950|9.850
36219|Cornberg|51.042|9.861
36242|AMAZON Logistik GmbH|50.846|9.678
36244|Libri GmbH|50.855|9.705
36246|Kreiskrankenhaus Bad Hersfeld GmbH|50.874|9.712
36247|Rexel Germany GmbH & Co. KG|50.868|9.709
36248|AMAZON Logistik GmbH|50.846|9.678
36249|AMAZON Logistik GmbH|50.846|9.678
36251|Ludwigsau|50.886|9.738
36266|Heringen (Werra)|50.883|9.987
36269|Philippsthal (Werra)|50.846|9.979
36272|Niederaula|50.800|9.600
36275|Kirchheim|50.833|9.567
36277|Schenklengsfeld|50.817|9.850
36280|Oberaula|50.850|9.467
36282|Hauneck|50.817|9.733
36284|Hohenroda|50.800|9.900
36286|Neuenstein|50.933|9.550
36287|Breitenbach am Herzberg|50.775|9.516
36289|Friedewald|50.883|9.867
36304|Alsfeld|50.752|9.271
36318|Schwalmtal|50.683|9.300
36320|Kirtorf|50.769|9.104
36323|Grebenau|50.742|9.473
36325|Feldatal|50.650|9.167
36326|Antrifttal|50.767|9.183
36329|Romrod|50.713|9.220
36338|Campe & Ohff|50.642|9.393
36339|Krankenhaus Eichhof|50.637|9.397
36341|Lauterbach|50.636|9.398
36355|Grebenhain|50.489|9.339
36358|Herbstein|50.536|9.387
36364|Bad Salzschlirf|50.624|9.508
36367|Wartenberg|50.617|9.450
36369|Lautertal|50.583|9.283
36380|ENTEGA AG|49.887|8.651
36381|Schlüchtern|50.365|9.583
36391|Sinntal|50.313|9.623
36396|Steinau an der Straße|50.314|9.463
36399|Freiensteinau|50.425|9.403
36404|Vacha|50.800|10.050
36414|Unterbreizbach|50.817|9.983
36419|Buttlar|50.700|9.953
36433|Immelborn|50.815|10.257
36448|Bad Liebenstein|50.825|10.351
36452|Brunnhartshausen|50.664|10.121
36456|Barchfeld|50.800|10.300
36457|Weilar|50.767|10.150
36460|Frauensee|50.835|10.117
36466|Wiesenthal|50.707|10.143
36469|Tiefenort|50.840|10.166
37069|Gothaer Lebensversicherung a.G.|51.525|9.948
37070|GDA Wohnstift Göttingen|51.538|9.930
37073|Göttingen|51.536|9.939
37075|Göttingen|51.551|9.933
37077|Göttingen|51.560|9.932
37079|Göttingen|51.533|9.933
37081|Göttingen|51.533|9.899
37083|Göttingen|51.513|9.954
37085|Göttingen|51.533|9.933
37096|Deutsche Telekom AG, NL Göttingen|51.563|9.923
37097|Agentur für Arbeit Göttingen|51.538|9.925
37099|Georg-August-Universität Bereich Humanmedizin Med. Fakultät|51.550|9.942
37100|Deutsche Post AG Niederlassung BRIEF Göttingen|51.519|9.891
37115|Duderstadt|51.513|10.259
37120|Bovenden|51.588|9.922
37124|Rosdorf|51.500|9.900
37127|Dransfeld|51.483|9.733
37130|Gleichen|51.467|10.033
37133|Friedland|51.419|9.918
37136|Ebergötzen|51.556|10.106
37139|Adelebsen|51.583|9.755
37154|Northeim|51.707|10.000
37170|Uslar|51.657|9.635
37176|Nörten-Hardenberg|51.629|9.936
37181|Hardegsen|51.652|9.831
37186|Moringen|51.699|9.871
37191|Katlenburg-Lindau|51.683|10.100
37194|Bodenfelde|51.637|9.574
37197|Hattorf am Harz|51.648|10.239
37199|Wulften|51.660|10.174
37213|Witzenhausen|51.333|9.858
37214|Witzenhausen|51.333|9.867
37215|Witzenhausen|51.333|9.867
37216|Witzenhausen|51.333|9.867
37217|Witzenhausen|51.333|9.867
37218|Witzenhausen|51.333|9.867
37235|Hessisch Lichtenau|51.200|9.719
37242|Bad Sooden-Allendorf|51.271|9.975
37247|Großalmerode|51.259|9.784
37249|Neu-Eichenberg|51.383|9.883
37267|Werra-Meißner-Kreis Der Kreisausschuß|51.189|10.051
37269|Eschwege|51.184|10.053
37276|Meinhard|51.217|10.067
37281|Wanfried|51.182|10.173
37284|Waldkappel|51.138|9.943
37287|Wehretal|51.150|10.000
37290|Meißner|51.200|9.933
37293|Herleshausen|51.006|10.167
37296|Ringgau|51.083|10.067
37297|Berkatal|51.233|9.917
37299|Weißenborn|51.125|10.116
37308|Schimberg|51.332|10.150
37318|Dieterode|51.333|10.029
37327|Hausen|51.386|10.332
37339|Gernrode|51.450|10.343
37345|Holungen|51.526|10.422
37351|Helmsdorf|51.315|10.317
37355|Niederorschel|51.363|10.471
37359|Küllstedt|51.260|10.250
37412|Herzberg am Harz|51.659|10.284
37431|Bad Lauterberg im Harz|51.633|10.470
37434|Wollbrandshausen|51.583|10.216
37441|Bad Sachsa|51.595|10.556
37444|Sankt Andreasberg|51.710|10.519
37445|Walkenried|51.583|10.617
37447|Wieda|51.634|10.587
37449|Zorge|51.633|10.633
37520|Osterode am Harz|51.727|10.251
37534|Gittelde|51.770|10.188
37539|Windhausen|51.801|10.223
37547|Kreiensen|51.854|9.965
37568|Deutsche Post E-POST Solutions GmbH|51.818|9.837
37571|Deutsche Post E-POST Solutions GmbH|51.818|9.837
37572|Deutsche Post CSC Costumer Service Center GmbH|51.814|9.882
37574|Einbeck|51.820|9.870
37581|Bad Gandersheim|51.872|10.025
37586|Dassel|51.802|9.689
37589|Kalefeld|51.800|10.033
37601|Geowell Erdwärme GmbH & Co.KG|51.823|9.451
37603|Holzminden|51.828|9.445
37619|Kirchbrak|51.972|9.504
37620|Halle|51.991|9.565
37627|Deensen|51.867|9.630
37632|Eimen|51.927|9.667
37633|Dielmissen|51.971|9.607
37635|Lüerdissen|51.953|9.624
37639|Bevern|51.858|9.494
37640|Golmbach|51.900|9.550
37642|Holenberg|51.917|9.583
37643|Negenborn|51.883|9.567
37647|Polle|51.917|9.404
37649|Heinsen|51.883|9.433
37669|IKK classic|51.778|9.384
37671|Höxter|51.775|9.382
37688|Beverungen|51.668|9.374
37691|Derental|51.722|9.408
37696|Marienmünster|51.833|9.217
37697|Lauenförde|51.659|9.387
37699|Fürstenberg|51.733|9.400
38023|Braunschweig|52.255|10.541
38083|AOK -Die Gesundheitskasse für Niedersachsen Beleglesezentrum|52.270|10.531
38084|Agentur für Arbeit Braunschweig|52.255|10.507
38089|ADAC Finanzservice|52.297|10.517
38090|Hospizstiftung für Braunschweig|52.252|10.518
38091|Deutsche Rentenversicherung Braunschweig - Hannover|52.255|10.535
38092|Techn. Universität|52.281|10.536
38093|Volkswagen Bank|52.303|10.515
38094|Volkswagen Leasing|52.303|10.515
38096|ÖFFENTLICHE VERSICHERUNG BRAUNSCHWEIG|52.250|10.517
38097|MDM Münzhandelsgesellschaft mbH Deutsche Münze|52.252|10.518
38098|MDM Münzhandelsgesellschaft mbH Deutsche Münze|52.252|10.518
38100|Braunschweig|52.265|10.523
38102|Braunschweig|52.258|10.537
38104|Braunschweig|52.283|10.582
38106|Braunschweig|52.279|10.543
38108|Braunschweig|52.301|10.569
38110|Braunschweig|52.328|10.476
38112|Braunschweig|52.302|10.498
38114|Braunschweig|52.276|10.513
38116|Braunschweig|52.267|10.533
38118|Braunschweig|52.259|10.500
38120|Braunschweig|52.255|10.488
38122|Braunschweig|52.224|10.499
38124|Braunschweig|52.226|10.527
38126|Braunschweig|52.244|10.559
38140|Deutsche Post AG Niederlassung BRIEF Braunschweig|52.318|10.477
38142|Deutsche Post AG Direkt Marketing Center Braunschweig|52.315|10.510
38143|Volksbank eG Braunschweig Wolfsburg|52.258|10.535
38144|Luftfahrt-Bundesamt|52.315|10.549
38154|Königslutter am Elm|52.251|10.817
38159|Vechelde|52.260|10.365
38162|Cremlingen|52.250|10.650
38165|Lehre|52.333|10.667
38170|Uehrde|52.133|10.767
38173|Veltheim|52.205|10.683
38176|Wendeburg|52.330|10.393
38179|Schwülper|52.348|10.446
38223|Salzgitter AG|52.161|10.431
38226|Salzgitter Lebenstedt|52.140|10.355
38228|Salzgitter Lesse|52.144|10.300
38229|Salzgitter Barum|52.124|10.362
38236|Alstom LHB|52.143|10.413
38237|MAN Truck & Bus GmbH|52.144|10.418
38239|Salzgitter Drütte|52.178|10.412
38259|Salzgitter|52.057|10.393
38268|Lengede|52.205|10.308
38271|Baddeckenstedt|52.083|10.233
38272|Burgdorf|52.144|10.218
38274|Elbe|52.083|10.283
38275|Haverlah|52.054|10.328
38277|Heere|52.067|10.250
38279|Sehlde|52.039|10.266
38281|Wolfenbüttel|52.159|10.535
38296|Mast-Jägermeister SE|52.167|10.547
38299|Ev.-luth. Landeskirche in Braunschweig Landeskirchenamt Referat 30|52.163|10.535
38300|Wolfenbüttel|52.158|10.558
38302|Wolfenbüttel|52.166|10.551
38304|Wolfenbüttel|52.142|10.548
38312|Ohrum|52.083|10.563
38315|Hornburg|52.034|10.538
38319|Remlingen|52.114|10.674
38321|Denkte|52.150|10.608
38322|Hedeper|52.067|10.683
38324|Kissenbrück|52.110|10.590
38325|Roklum|52.067|10.741
38327|Semmenstedt|52.094|10.697
38329|Wittmar|52.130|10.640
38346|Agentur für Arbeit Helmstedt|52.223|11.019
38350|Helmstedt|52.228|11.010
38364|Schöningen|52.138|10.967
38367|Fitnesswerk Kundenservice|52.301|11.013
38368|Grasleben|52.301|10.975
38372|Büddenstedt|52.170|11.019
38373|Frellstedt|52.217|10.910
38375|Räbke|52.196|10.879
38376|Süpplingenburg|52.251|10.910
38378|Warberg|52.181|10.920
38379|Wolsdorf|52.191|10.939
38381|Jerxheim|52.082|10.898
38382|Beierstedt|52.074|10.858
38384|Gevensleben|52.077|10.822
38385|Ingeleben|52.107|10.873
38387|Söllingen|52.090|10.925
38388|Twieflingen|52.125|10.917
38432|LSW LandE Stadtwerke Wolfsburg GmbH & Co.KG|52.428|10.793
38433|BKK FTE|52.436|10.861
38435|AUTOSTADT GmbH|52.430|10.792
38436|Volkswagen AG|52.426|10.797
38438|Auto 5000 GmbH|52.426|10.797
38439|BARMER|52.427|10.792
38440|Wolfsburg|52.424|10.781
38442|Wolfsburg|52.420|10.719
38444|Wolfsburg|52.400|10.753
38446|Wolfsburg|52.381|10.829
38448|Wolfsburg|52.423|10.822
38458|Velpke|52.408|10.936
38459|Bahrdorf|52.386|11.000
38461|Danndorf|52.425|10.913
38462|Grafhorst|52.445|10.945
38464|Groß Twülpstedt|52.374|10.919
38465|Brome|52.600|10.938
38467|Bergfeld|52.544|10.845
38468|Ehra-Lessien|52.567|10.800
38470|Parsau|52.535|10.890
38471|Rühen|52.486|10.886
38473|Tiddische|52.517|10.800
38474|Tülau|52.576|10.878
38476|Barwedel|52.522|10.775
38477|Jembke|52.500|10.767
38479|Tappenbeck|52.471|10.741
38486|Dönitz|52.612|11.082
38489|Jübar|52.686|11.010
38516|Deutsche Post AG Filiale Gifhorn 1|52.488|10.545
38518|Gifhorn|52.478|10.551
38524|Sassenburg|52.517|10.633
38526|BTN Versandhandel GmbH|52.381|10.539
38527|Meine|52.385|10.539
38528|Adenbüttel|52.380|10.451
38530|Didderse|52.380|10.403
38531|Rötgesbüttel|52.417|10.533
38533|Vordorf|52.365|10.520
38536|Meinersen|52.474|10.352
38539|Müden (Aller)|52.533|10.367
38542|Leiferde|52.440|10.435
38543|Hillerse|52.417|10.400
38547|Calberlah|52.421|10.623
38550|Isenbüttel|52.433|10.583
38551|Ribbesbüttel|52.434|10.510
38553|Wasbüttel|52.413|10.594
38554|Weyhausen|52.462|10.717
38556|Bokensdorf|52.500|10.717
38557|Osloß|52.469|10.680
38559|Wagenhoff|52.552|10.523
38640|Goslar|51.915|10.424
38642|Goslar|51.908|10.475
38644|Goslar Hahnenklee-Bockswiese|51.937|10.403
38667|Bad Harzburg Bad Harzburg|51.899|10.554
38678|Clausthal-Zellerfeld|51.809|10.338
38685|Langelsheim|51.924|10.387
38690|Vienenburg|51.952|10.564
38700|Braunlage|51.727|10.611
38704|Liebenburg|52.022|10.432
38707|Altenau|51.817|10.437
38709|Wildemann|51.828|10.281
38717|DVD-Logistik Center|51.879|10.155
38723|Seesen|51.891|10.178
38729|Hahausen|51.989|10.267
38817|Agentur für Arbeit Sachsen-Anhalt West|51.895|11.059
38820|Halberstadt|51.896|11.056
38822|Sargstedt|51.936|10.950
38828|Wegeleben|51.884|11.174
38829|Harsleben|51.867|11.100
38832|Borek Kommunikation GmbH|51.966|10.699
38835|Schauen|51.982|10.714
38836|Dardesheim|52.009|10.896
38838|Schlanstedt|51.997|10.997
38845|Ascopharm GmbH|51.844|10.766
38855|Danstedt|51.892|10.804
38871|Ilsenburg|51.901|10.725
38875|Elend|51.743|10.722
38877|Benneckenstein|51.668|10.717
38879|Schierke|51.764|10.662
38889|Altenbrak|51.767|10.948
38895|Derenburg|51.860|10.970
38899|Stiege|51.687|10.854
38999|DHL Home Delivery GmbH Logistik Center Braunschweig|52.237|10.492
39014|Magdeburg|52.082|11.586
39081|STARK Deutschland GmbH|52.173|11.671
39082|HUK-Coburg|52.120|11.632
39083|Amtsgericht|52.127|11.633
39084|AOK Sachsen-Anhalt|52.144|11.640
39085|Agentur für Arbeit Sachsen-Anhalt Nord|52.138|11.649
39087|Städtisches Klinikum Magdeburg|52.157|11.582
39088|Regierungspräsidium Sachsen-Anhalt|52.133|11.621
39091|Deutsche Versicherungs-AG|52.115|11.611
39092|IKK gesund plus|52.153|11.632
39093|Industrie- und Handelskammer|52.132|11.639
39094|Landtag von Sachsen-Anhalt|52.126|11.634
39097|Medizinische Fakultät der Otto-von-Guericke-Universität|52.101|11.620
39098|Stadtsparkasse Magdeburg|52.152|11.639
39099|Otto-von-Guericke-Universität|52.139|11.641
39104|Magdeburg|52.124|11.632
39106|Magdeburg|52.147|11.650
39108|Magdeburg|52.133|11.617
39110|Magdeburg|52.126|11.601
39112|Magdeburg|52.110|11.601
39114|Magdeburg|52.133|11.617
39116|Magdeburg|52.082|11.586
39118|Magdeburg|52.133|11.617
39120|Magdeburg|52.082|11.621
39122|Magdeburg|52.089|11.659
39124|Magdeburg|52.164|11.633
39126|Magdeburg|52.181|11.650
39128|Magdeburg|52.162|11.617
39130|Magdeburg|52.156|11.579
39148|Deutsche Post AG Rücksendezentrum Magdeburg|52.052|11.594
39149|Deutsche Post AG Nachsendezentrum Magdeburg|52.052|11.594
39157|Bundesagentur für Arbeit Zentrale Kindergeld-Service (ZKGS)|52.129|11.630
39164|Wanzleben|52.065|11.433
39167|Klein Rodensleben|52.140|11.440
39171|Sülzetal|52.017|11.550
39175|Biederitz|52.144|11.759
39178|E.ON Avacon AG|52.197|11.599
39179|Barleben|52.194|11.589
39217|Schönebeck (Elbe)|52.018|11.724
39218|Schönebeck (Elbe)|52.018|11.724
39221|Eickendorf|51.962|11.705
39240|Brumby|51.902|11.867
39245|Dannigkow|52.061|11.825
39249|Gnadau|51.972|11.842
39258|Unfallkasse Sachsen-Anhalt|51.961|12.084
39261|Zerbst|51.966|12.085
39264|Güterglück|52.010|12.081
39279|Hobeck|52.096|12.041
39288|Burg|52.267|11.863
39291|Pietzpuhl|52.215|11.914
39307|Parchen|52.379|12.184
39317|Elbe-Parey|52.383|12.017
39319|Redekin|52.484|12.072
39326|Samswegen|52.246|11.584
39340|Haldensleben|52.301|11.430
39343|Morsleben|52.222|11.263
39345|Vahldorf|52.324|11.406
39356|Siestedt|52.314|11.098
39359|Velsdorf|52.395|11.185
39365|Sommersdorf|52.148|11.210
39387|Schermcke|52.053|11.200
39393|Am Großen Bruch Hamersleben|52.090|11.072
39397|Gröningen|51.946|11.190
39398|Alikendorf|52.004|11.322
39400|Deutsche Post AG Niederlassung BRIEF Magdeburg|52.052|11.594
39418|Staßfurt|51.834|11.576
39434|Hecklingen bei Staßfurt|51.850|11.533
39435|Groß Börnecke|51.933|11.473
39439|Rathmannsdorf|51.796|11.613
39443|Löbnitz|51.878|11.644
39444|Hecklingen|51.847|11.534
39446|Löderburg|51.876|11.540
39448|Westeregeln|51.963|11.393
39517|Schönwalde (Altmark)|52.414|11.838
39524|Kamern|52.697|12.067
39539|Havelberg|52.831|12.075
39576|Stendal|52.607|11.859
39579|Bellingen|52.614|11.756
39590|Storkau (Elbe)|52.570|11.961
39596|Sanne|52.693|11.928
39599|Vinzelberg|52.562|11.659
39606|Krevese|52.791|11.655
39615|Neukirchen (Altmark)|52.889|11.698
39619|Schrampe|52.867|11.482
39624|Berkau|52.697|11.427
39629|Könnigde|52.634|11.567
39638|Wannefeld|52.528|11.392
39646|Oebisfelde|52.434|10.988
39649|Miesterhorst|52.508|11.174
40180|Agentur für Arbeit Düsseldorf|51.236|6.820
40181|Kassenzahnärztliche Vereinigung Nordrhein|51.237|6.805
40182|Kassenärztliche Vereinigung Nordrhein Hauptstelle|51.252|6.765
40186|LeasePlan Deutschland GmbH|51.194|6.706
40187|Deutsche Rentenversicherung Rheinland|51.218|6.779
40188|NRW.BANK|51.217|6.771
40189|Deutsche Bank AG|51.222|6.778
40190|Minsterium für Umwelt und Naturschutz, Landwirtschaft u.Verbraucherschutz NRW|51.216|6.764
40191|Henkel AG & Co. KGaA|51.176|6.839
40192|Landesamt für Besoldung und Versorgung NRW|51.253|6.777
40193|IT. NRW|51.245|6.778
40194|Deutsche Rentenversicherung Rheinland|51.218|6.779
40195|Provinzial Versicherung AG|51.196|6.812
40196|Rheinische Post|51.234|6.699
40198|ERGO Versicherung AG|51.239|6.785
40199|Portigon AG|51.213|6.763
40202|HUK-Coburg|51.236|6.821
40204|Heinrich-Heine-Universität|51.193|6.795
40210|Düsseldorf|51.222|6.790
40211|Düsseldorf|51.228|6.786
40212|Düsseldorf|51.223|6.783
40213|Düsseldorf|51.225|6.774
40215|Düsseldorf|51.217|6.784
40217|Düsseldorf|51.216|6.777
40219|Düsseldorf|51.212|6.764
40221|Düsseldorf|51.200|6.756
40223|Düsseldorf|51.200|6.773
40225|Düsseldorf|51.206|6.788
40227|Düsseldorf|51.212|6.807
40229|Düsseldorf|51.198|6.841
40231|Düsseldorf|51.217|6.825
40233|Düsseldorf|51.221|6.812
40235|Düsseldorf|51.230|6.822
40237|Düsseldorf|51.235|6.819
40239|Düsseldorf|51.217|6.767
40250|Deutsche Post AG Niederlassung BRIEF Düsseldorf|51.124|6.933
40251|Eurotops GVV Versand GmbH|51.122|6.935
40252|BARMER|51.227|6.708
40260|billbox GmbH|51.102|6.887
40300|Commerzbank AG|51.242|6.739
40302|Landesamt für Besoldung und Versorgung NRW|51.253|6.777
40340|Landesamt für Besoldung und Versorgung NRW|51.253|6.777
40463|Deutsche Glasfaser Holding GmbH|51.273|6.767
40464|ARAG|51.250|6.801
40466|AOK Rheinland/Hamburg Die Gesundheitskasse|51.289|6.797
40467|Daimler AG|51.255|6.786
40468|Düsseldorf|51.256|6.781
40470|Düsseldorf|51.252|6.814
40472|Düsseldorf|51.269|6.810
40474|Düsseldorf|51.270|6.748
40476|Düsseldorf|51.246|6.785
40477|Düsseldorf|51.237|6.779
40479|Düsseldorf|51.217|6.767
40489|Düsseldorf|51.217|6.767
40541|BKK für Heilberufe|51.241|6.721
40542|ZA Zahnärztliche Abrechnungsgesellschaft AG|51.228|6.717
40543|Vodafone GmbH|51.233|6.715
40545|Düsseldorf|51.217|6.767
40547|Düsseldorf|51.243|6.743
40549|Düsseldorf|51.230|6.713
40589|Düsseldorf|51.167|6.825
40591|Düsseldorf|51.195|6.832
40593|Düsseldorf|51.217|6.767
40595|Düsseldorf|51.217|6.767
40597|Düsseldorf|51.166|6.877
40599|Düsseldorf|51.181|6.860
40625|Düsseldorf|51.232|6.857
40627|Düsseldorf|51.217|6.767
40629|Düsseldorf|51.260|6.890
40667|Meerbusch|51.250|6.690
40668|Meerbusch|51.304|6.672
40670|Meerbusch|51.273|6.648
40699|Erkrath|51.222|6.908
40718|PB Lebensversicherung AG|51.165|6.931
40721|Hilden|51.169|6.925
40723|Hilden|51.158|6.939
40724|Hilden|51.180|6.947
40764|Langenfeld|51.108|6.948
40786|Schwarz Pharma AG|51.090|6.894
40789|Monheim am Rhein Baumberg|51.100|6.900
40815|Haus & Hobby Versand GmbH|51.254|6.951
40816|Agentur für Arbeit Mettmann|51.256|6.986
40822|Mettmann|51.250|6.975
40832|Ratingen|51.300|6.850
40842|Esprit Europe GmbH|51.290|6.866
40878|Ratingen|51.292|6.848
40880|Ratingen|51.300|6.850
40882|Ratingen|51.298|6.859
40883|Ratingen|51.300|6.850
40885|Ratingen|51.339|6.853
41050|Stadt Mönchengladbach Der Oberbürgermeister|51.191|6.439
41052|Santander Consumer Bank AG CC Bank AG|51.195|6.424
41054|Agentur für Arbeit Mönchengladbach|51.195|6.449
41061|Mönchengladbach|51.196|6.439
41063|Mönchengladbach|51.200|6.433
41065|Mönchengladbach|51.191|6.447
41066|Mönchengladbach|51.225|6.484
41068|Mönchengladbach|51.198|6.391
41069|Mönchengladbach|51.177|6.402
41169|Mönchengladbach|51.200|6.433
41179|Mönchengladbach|51.172|6.341
41189|Mönchengladbach|51.139|6.410
41199|Mönchengladbach|51.129|6.439
41200|MyBrands-Zalando GmbH|51.112|6.438
41236|Mönchengladbach|51.167|6.443
41238|Mönchengladbach|51.151|6.470
41239|Mönchengladbach|51.160|6.417
41260|Deutsche Post AG Niederlassung BRIEF Mönchengladbach|51.118|6.441
41261|RCI Banque S.A. Niederlassung Deutschland|51.165|6.762
41334|Nettetal|51.325|6.233
41352|Korschenbroich|51.191|6.513
41363|Jüchen|51.100|6.500
41366|Schwalmtal|51.217|6.267
41372|Niederkrüchten|51.211|6.178
41379|Brüggen|51.240|6.184
41424|Bank 11 für Privatkunden und Handel GmbH|51.203|6.713
41452|QVC eDistribution Inc. & Co.KG|51.034|6.256
41453|3 M Deutschland GmbH|51.197|6.715
41455|BCA Autoauktionen GmbH Dokumentenverwaltung|51.204|6.708
41456|AOK Rheinland/Hamburg-Die Gesundheitsk. Regionaldirektion Neuss|51.196|6.693
41457|Mitutoyo Deutschland GmbH|51.157|6.745
41460|Neuss|51.201|6.694
41462|Neuss|51.215|6.663
41464|Neuss|51.184|6.682
41466|Neuss|51.168|6.685
41468|Neuss|51.165|6.752
41469|Neuss|51.158|6.733
41470|Neuss|51.200|6.683
41472|Neuss|51.200|6.683
41513|Speira GmbH|51.087|6.594
41515|Grevenbroich|51.090|6.607
41516|Grevenbroich|51.129|6.625
41517|Grevenbroich|51.083|6.583
41538|Bayer AG|51.085|6.817
41539|Dormagen|51.096|6.840
41540|Dormagen|51.092|6.811
41541|Dormagen|51.127|6.807
41542|Dormagen|51.113|6.775
41561|Gärtner Pötschke Kaarst GmbH|51.222|6.604
41564|Kaarst|51.229|6.619
41569|Rommerskirchen|51.033|6.683
41747|Viersen|51.256|6.392
41748|Viersen|51.250|6.383
41749|Viersen|51.285|6.387
41751|Viersen|51.250|6.383
41812|Erkelenz|51.080|6.315
41833|QVC eDistribution Inc. & Co.KG|51.034|6.256
41836|Hückelhoven|51.056|6.227
41844|Wegberg|51.142|6.284
41849|Wassenberg|51.100|6.155
42093|Zentrale Paketermittlung|51.214|7.058
42094|Barmenia Krankenversicherung a.G. -Allgemeine Versicherungen-|51.251|7.159
42095|Bau-Berufsgenossenschaft Wuppertal|51.253|7.128
42096|Bayer AG|51.249|7.117
42097|Technische Akademie Wuppertal e.V.|51.256|7.146
42098|Krankenversorgung der Bundesbahnbeamten|51.249|7.142
42099|Krankenversorgung der Bundesbahnbeamten|51.254|7.154
42101|DEVK Deutsche Eisenbahnversicherung|51.256|7.161
42103|Wuppertal|51.257|7.151
42105|Wuppertal|51.265|7.131
42107|Wuppertal|51.262|7.151
42109|Wuppertal|51.276|7.156
42111|Wuppertal|51.267|7.183
42113|Wuppertal|51.268|7.128
42115|Wuppertal|51.250|7.103
42117|Wuppertal|51.250|7.124
42119|Wuppertal|51.244|7.166
42266|BARMER|51.244|7.184
42268|Agentur für Arbeit Wuppertal|51.262|7.170
42269|Stadtverwaltung Wuppertal|51.272|7.200
42270|Vorwerk SE & Co. KG|51.273|7.200
42271|BARMER Vertriebspartnerteam|51.269|7.188
42272|Johnson Controls Interiors GmbH|51.269|7.170
42273|akf Bank GmbH & Co. KG|51.286|7.225
42275|Wuppertal|51.272|7.204
42277|Wuppertal|51.274|7.220
42279|Wuppertal|51.308|7.252
42281|Wuppertal|51.288|7.194
42283|Wuppertal|51.270|7.184
42285|Wuppertal|51.259|7.170
42287|Wuppertal|51.243|7.207
42289|Wuppertal|51.267|7.183
42300|Deutsche Post AG Direkt Marketing Center Düsseldorf|51.222|6.793
42327|Wuppertal|51.242|7.060
42329|Wuppertal|51.222|7.064
42337|Knipex-Werk Gustav Putsch KG|51.211|7.144
42347|GEFA BANK GmbH|51.252|7.134
42349|Wuppertal|51.216|7.142
42369|Wuppertal|51.230|7.202
42387|Einkaufsbüro Deutscher Eisenhändler GmbH|51.282|7.264
42389|Wuppertal|51.273|7.235
42399|Wuppertal|51.267|7.183
42409|Deutsche Post AG Niederlassung BRIEF Wuppertal|51.214|7.058
42477|Radevormwald|51.202|7.360
42489|Wülfrath|51.282|7.038
42499|Hückeswagen|51.150|7.345
42547|Stadtverwaltung Velbert|51.339|7.043
42549|Velbert|51.334|7.027
42551|Velbert|51.343|7.059
42553|Velbert|51.300|7.091
42555|Velbert|51.352|7.130
42577|Kiekert AG|51.325|6.956
42579|Heiligenhaus|51.327|6.971
42645|cisbox GmbH c/o CISBOX 139044|51.163|7.086
42648|DAK Deutsche Angestellten Krankenkasse|51.173|7.084
42649|Avena GmbH|51.170|7.046
42651|Solingen|51.173|7.094
42653|Solingen|51.188|7.079
42655|Solingen|51.176|7.065
42657|Solingen|51.153|7.059
42659|Solingen|51.160|7.104
42697|Solingen|51.161|7.002
42699|Solingen|51.156|7.015
42715|Die BERGISCHE Krankenkasse|51.192|7.062
42717|Krups GmbH|51.194|7.068
42719|Solingen|51.182|7.045
42781|Haan|51.194|7.013
42799|Leichlingen|51.106|7.019
42849|Stadtsparkasse Remscheid|51.181|7.186
42850|Vaillant GmbH|51.171|7.211
42853|Remscheid|51.180|7.187
42855|Remscheid|51.181|7.207
42857|Remscheid|51.178|7.166
42859|Remscheid|51.183|7.200
42895|PARAT-Werk Schönenbach GmbH & Co. KG|51.183|7.255
42897|Remscheid|51.183|7.256
42899|Remscheid|51.220|7.241
42926|Stadtverwaltung Wermelskirchen|51.143|7.222
42929|Wermelskirchen|51.140|7.216
44111|Deutsche Post AG Direkt Marketing Center|51.520|7.458
44112|Deutsche Post AG, Finance Operations SSC Accounting Kreditoren|51.520|7.458
44113|DHL Freight GmbH c/o Deutsche Post AG Finance Operations Deutschland|51.520|7.458
44115|Amtsgericht|51.516|7.478
44116|Agentur für Arbeit Dortmund|51.520|7.459
44117|Familienkasse Nordrhein-Westfalen-Ost|51.508|7.470
44118|Continentale Krankenversicherung|51.502|7.468
44119|Continentale Sachversicherung|51.502|7.468
44120|JobCenter Dortmund Wendepunkt|51.499|7.476
44121|Signal Iduna Gruppe|51.498|7.464
44122|Stadtverwaltung|51.512|7.468
44123|ServiceDO GmbH|51.508|7.457
44124|RWE Service GmbH|51.499|7.479
44125|Versorgungsamt|51.512|7.434
44126|Berufsgenossenschaft Nahrungsmittel und Gastgewerbe|51.505|7.468
44127|Agentur für Arbeit Dortmund|51.510|7.480
44128|St.-Johannes-Hospital|51.510|7.462
44129|Deutsche Post AG Service Niederlassung Human Resources Deutschland|51.514|7.458
44130|Deutsche Postbank AG|51.510|7.462
44131|Deutsche Postbank AG Niederlassung Dortmund|51.510|7.462
44133|HUK-Coburg|51.506|7.470
44135|Dortmund|51.513|7.477
44137|Dortmund|51.510|7.460
44139|Dortmund|51.499|7.472
44141|Dortmund|51.504|7.500
44143|Dortmund|51.521|7.518
44145|Dortmund|51.529|7.480
44147|Dortmund|51.520|7.438
44149|Dortmund|51.501|7.406
44221|Technische Universität Dortmund|51.484|7.414
44222|Universitätsbibliothek|51.493|7.416
44225|Dortmund|51.476|7.443
44227|Dortmund|51.444|7.455
44229|Dortmund|51.446|7.464
44261|Berufsgenossenschaft Holz und Metall Bezirksverwaltung|51.496|7.498
44263|Dortmund|51.485|7.500
44265|Dortmund|51.461|7.484
44267|Dortmund|51.469|7.515
44269|Dortmund|51.486|7.537
44280|RTL Teleshopping|51.502|7.569
44285|Materialprüfungsamt Nordrhein-Westfalen|51.502|7.569
44287|Dortmund|51.500|7.550
44289|Dortmund|51.516|7.468
44309|Dortmund|51.525|7.548
44319|Dortmund|51.530|7.597
44328|Dortmund|51.553|7.538
44329|Dortmund|51.516|7.468
44339|Dortmund|51.561|7.466
44357|Dortmund|51.516|7.468
44359|Dortmund|51.572|7.389
44369|Dortmund|51.529|7.414
44379|Dortmund|51.525|7.368
44388|Dortmund|51.501|7.337
44401|Commerzbank AG Com TS Mailservice Dortmund|51.503|7.497
44402|IKK classic|51.518|7.465
44530|Stadtverwaltung Lünen|51.614|7.520
44532|Lünen|51.607|7.524
44534|Lünen|51.619|7.522
44536|Lünen|51.599|7.468
44573|Bundesknappschaft Geschäftsstelle|51.561|7.310
44575|Castrop-Rauxel|51.550|7.317
44577|Castrop-Rauxel|51.550|7.317
44579|Castrop-Rauxel|51.550|7.317
44581|Castrop-Rauxel|51.550|7.317
44621|NWB Verlag GmbH & Co. KG|51.538|7.222
44623|Herne|51.543|7.219
44625|Herne|51.532|7.206
44627|Herne|51.550|7.217
44628|Herne|51.550|7.217
44629|Herne|51.549|7.215
44647|St. Anna-Hospital|51.538|7.166
44649|Herne|51.533|7.161
44651|Herne|51.550|7.217
44652|Herne|51.531|7.170
44653|Herne|51.545|7.169
44771|Agentur für Arbeit Bochum|51.473|7.225
44772|Vodafone GmbH, Vodafone Shop, Kundenservice Mittelstand|51.516|7.208
44773|Studienkreis GmbH|51.462|7.234
44774|GLS Gemeinschaftsbank eG|51.471|7.220
44775|VIACTIV Krankenkasse|51.471|7.271
44776|ARAL Aktiengesellschaft|51.478|7.228
44778|Faber GmbH|51.447|7.228
44779|FABER GmbH & Co. KG|51.447|7.228
44780|Ruhr-Universität Bochum|51.446|7.260
44781|Deutsche Rentenversicherung Knappschaft-Bahn-See|51.471|7.215
44782|Crown Westfalen Bank AG|51.480|7.221
44784|Vonovia SE|51.469|7.263
44785|Familienkasse Nordrhein-Westfalen-Nord|51.473|7.225
44787|Bochum|51.480|7.218
44789|Bochum|51.466|7.249
44791|Bochum|51.490|7.249
44793|Bochum|51.482|7.187
44795|Bochum|51.450|7.198
44797|Bochum|51.428|7.242
44799|Bochum|51.451|7.239
44801|Bochum|51.483|7.217
44803|Bochum|51.464|7.245
44805|Bochum|51.518|7.272
44807|Bochum|51.516|7.212
44809|Bochum|51.500|7.194
44863|D & W Auto, Sport + Zubehör Handelsgesellschaft mbH & Co. KG|51.475|7.152
44866|Bochum|51.481|7.149
44867|Bochum|51.465|7.142
44869|Bochum|51.466|7.157
44879|Bochum|51.427|7.154
44892|Bochum|51.474|7.311
44894|Bochum|51.492|7.311
45058|RAG Aktiengesellschaft|51.486|7.032
45060|Deutsche Rentenversicherung Rentenversicherung|51.453|7.018
45061|Deichmann SE|51.462|6.928
45062|Commerzbank AG Regionalcenter Essen|51.454|7.010
45063|ThyssenKrupp AG|51.462|6.994
45064|VIACTIV Krankenkasse|51.467|7.024
45091|Deutsche Rentenversicherung Knappschaft-Bahn-See|51.453|7.018
45092|Medion AG|51.459|7.059
45093|Deutsche Rentenversicherung Sozialmedizinischer Dienst SMD|51.453|7.018
45095|Knappschaft Kranken- und Pflegeversicherung|51.453|7.018
45097|OPTA-DATA Abrechnungs GmbH|51.457|6.990
45098|Agentur für Arbeit Essen|51.460|7.004
45099|DAK DigiZ Essen|51.459|7.020
45102|Deutsche Rentenversicherung Knappschaft-Bahn-See|51.471|7.215
45113|HUK-Coburg|51.454|7.016
45114|GALERIA Karstadt Kaufhof GmbH Scanstelle|51.417|6.979
45115|Deutsche Rentenversicherung Knappschaft-Bahn-See|51.453|7.018
45116|Berufsgenossenschaft Handel und Warendistribution|51.455|7.010
45117|Polizeipräsident Essen|51.447|7.007
45119|GALERIA Karstadt Kaufhof GmbH Hauptverwaltung|51.417|6.979
45120|DDG-Deutsches Dienstleistungszentrum für das Gesundheitswesen GmbH|51.473|7.027
45121|Stadtverwaltung|51.458|7.018
45122|Universitätsklinikum Essen|51.436|6.990
45123|FUNKE MEDIEN GmbH NRW|51.462|7.004
45124|Novitas BKK|51.448|7.023
45125|Deutsche Postbank AG Niederlassung Essen|51.450|7.013
45126|Deutsche Post AG Direkt Marketing Center Essen|51.452|7.012
45127|Essen|51.453|7.010
45128|Essen|51.446|7.010
45130|Essen|51.434|7.016
45131|Essen|51.427|6.997
45133|Essen|51.411|6.993
45134|Essen|51.423|7.030
45136|Essen|51.435|7.035
45138|Essen|51.447|7.038
45139|Essen|51.460|7.044
45141|Essen|51.471|7.022
45143|Essen|51.463|6.974
45144|Essen|51.450|7.017
45145|Essen|51.449|6.973
45147|Essen|51.441|6.986
45149|Essen|51.421|6.971
45195|Deutsche Post AG, Abt. 1U1|50.716|7.130
45196|Deutsche Post AG, Abt. 1U1|50.716|7.130
45219|Essen|51.450|7.017
45239|Essen|51.381|7.017
45257|Essen|51.394|7.082
45259|Essen|51.450|7.017
45276|Essen|51.447|7.082
45277|Essen|51.450|7.017
45279|Essen|51.450|7.017
45289|Essen|51.416|7.122
45307|Essen|51.461|7.079
45309|Essen|51.480|7.071
45326|Essen|51.484|7.005
45327|Essen|51.499|7.049
45329|Essen|51.503|7.007
45355|Essen|51.470|6.952
45356|Essen|51.482|6.975
45357|Essen|51.492|6.940
45359|Essen|51.468|6.917
45365|Deutsche Post AG Niederlassung Briefpost|51.500|6.987
45403|Mülheim an der Ruhr|51.433|6.883
45466|Tengelmann Warenhandelsgesellschaft KG|51.435|6.881
45468|Mülheim an der Ruhr|51.427|6.881
45470|Mülheim an der Ruhr|51.419|6.894
45472|Mülheim an der Ruhr|51.437|6.957
45473|Mülheim an der Ruhr|51.442|6.898
45475|Mülheim an der Ruhr|51.459|6.888
45476|Mülheim an der Ruhr|51.449|6.861
45478|Mülheim an der Ruhr|51.433|6.822
45479|Mülheim an der Ruhr|51.422|6.857
45481|Mülheim an der Ruhr|51.400|6.877
45523|Finanzamt Hattingen|51.400|7.177
45525|Hattingen|51.395|7.178
45527|Hattingen|51.400|7.167
45529|Hattingen|51.400|7.167
45549|Sprockhövel|51.347|7.243
45630|Agentur für Arbeit Recklinghausen|51.618|7.204
45655|Deutsche Telekom AG Niederlassung Recklinghausen|51.614|7.195
45657|Recklinghausen|51.613|7.196
45659|Recklinghausen|51.601|7.193
45661|Recklinghausen|51.617|7.200
45663|Recklinghausen|51.579|7.216
45665|Recklinghausen|51.602|7.218
45697|ALDI GmbH & Co. KG|51.593|7.129
45699|Herten|51.596|7.144
45701|Herten|51.600|7.096
45711|Datteln|51.656|7.345
45721|Haltern am See|51.729|7.167
45729|Manufactum GmbH|51.618|7.420
45731|Waltrop|51.621|7.402
45739|Oer-Erkenschwick|51.642|7.264
45765|Verlag J.Bauer KG|51.660|7.096
45768|Marl|51.648|7.085
45770|Marl|51.657|7.110
45772|Marl|51.674|7.134
45801|Deutsche Post AG Filiale Gelsenkirchen 1|51.513|7.091
45833|Sirius Inkasso GmbH|51.217|6.804
45835|Agentur für Arbeit Gelsenkirchen|51.511|7.091
45875|Stadtverwaltung|51.509|7.108
45876|Veba Oel AG|51.608|7.046
45877|Agentur für Arbeit Gelsenkirchen-Buer|51.576|7.057
45879|Gelsenkirchen|51.509|7.097
45881|Gelsenkirchen|51.521|7.075
45883|Gelsenkirchen|51.522|7.058
45884|Gelsenkirchen|51.487|7.083
45886|Gelsenkirchen|51.497|7.114
45888|Gelsenkirchen|51.519|7.122
45889|Gelsenkirchen|51.531|7.114
45891|Gelsenkirchen|51.559|7.084
45892|Gelsenkirchen|51.575|7.117
45894|Gelsenkirchen|51.579|7.058
45896|Gelsenkirchen|51.607|7.049
45897|Gelsenkirchen|51.572|7.047
45899|Gelsenkirchen|51.533|7.023
45964|Gladbeck|51.571|6.983
45966|Gladbeck|51.584|6.975
45968|Gladbeck|51.557|7.003
46020|Jobcenter Oberhausen|51.480|6.864
46040|Agentur für Arbeit Oberhausen|51.480|6.864
46042|Stadt Oberhausen|51.474|6.860
46045|Oberhausen|51.471|6.857
46047|Oberhausen|51.483|6.880
46049|Oberhausen|51.477|6.841
46117|Oberhausen|51.501|6.886
46119|Oberhausen|51.467|6.850
46142|MAN Gutehoffnungshütte AG|51.515|6.849
46145|Oberhausen|51.526|6.852
46147|Oberhausen|51.535|6.812
46149|Oberhausen|51.517|6.833
46236|Bottrop|51.523|6.925
46238|Bottrop|51.530|6.968
46240|Bottrop|51.517|6.917
46242|Bottrop|51.521|6.907
46244|Bottrop|51.606|6.915
46282|Dorsten|51.657|6.966
46284|Dorsten|51.681|6.963
46286|Dorsten|51.738|7.007
46322|St.-Marien-Hospital GmbH|51.847|6.860
46325|Borken|51.844|6.858
46342|Velen|51.895|6.988
46348|Raesfeld|51.767|6.850
46354|Südlohn|51.933|6.867
46359|Heiden|51.833|6.933
46393|Rose Bikes GmbH|51.835|6.615
46395|Bocholt|51.821|6.606
46397|Bocholt|51.841|6.624
46399|Bocholt|51.845|6.604
46414|Rhede|51.835|6.696
46419|Isselburg|51.832|6.464
46444|Volksbank Emmerich-Rees eG|51.832|6.247
46446|Emmerich|51.839|6.248
46459|Rees|51.810|6.400
46480|Agentur für Arbeit Wesel|51.667|6.609
46482|Dienstleistungszentrum für Krankenkassen GmbH|51.663|6.668
46483|Wesel|51.667|6.620
46485|Wesel|51.664|6.682
46487|Wesel|51.683|6.576
46499|Hamminkeln|51.733|6.590
46509|Xanten|51.659|6.453
46514|Schermbeck|51.683|6.867
46519|Alpen|51.583|6.517
46535|Dinslaken|51.559|6.736
46537|Dinslaken|51.577|6.747
46539|Dinslaken|51.568|6.763
46562|Voerde|51.625|6.652
46569|Hünxe|51.650|6.783
47044|Agentur für Arbeit Duisburg|51.439|6.784
47048|Universität Duisburg-Essen Campus Duisburg|51.429|6.800
47049|Stadtverwaltung Duisburg|51.431|6.759
47050|NOVITAS BKK|51.440|6.763
47051|Duisburg|51.429|6.774
47053|Duisburg|51.422|6.755
47055|Duisburg|51.403|6.770
47057|Duisburg|51.422|6.796
47058|Duisburg|51.435|6.786
47059|Duisburg|51.438|6.743
47118|Rhenus Maritime Services GmbH|51.453|6.733
47119|Duisburg|51.463|6.733
47137|Duisburg|51.468|6.771
47138|Duisburg|51.433|6.750
47139|Duisburg|51.478|6.733
47161|ThyssenKrupp Steel Europe AG|51.492|6.742
47163|Evang. u. Johann. Krankenanstalt Duisburg-Nord / Oberhausen GmbH|51.505|6.763
47166|Duisburg|51.491|6.774
47167|Duisburg|51.507|6.796
47169|Duisburg|51.504|6.754
47178|Duisburg|51.433|6.750
47179|Duisburg|51.433|6.750
47198|Duisburg|51.450|6.690
47199|Duisburg|51.433|6.750
47226|Duisburg|51.408|6.721
47228|Duisburg|51.413|6.696
47229|Duisburg|51.391|6.707
47239|Duisburg|51.393|6.656
47249|Duisburg|51.383|6.752
47259|Duisburg|51.361|6.725
47269|Duisburg|51.360|6.779
47279|Duisburg|51.393|6.798
47299|Deutsche Post AG Niederlassung BRIEF Duisburg|51.430|6.692
47300|Daimler AG Niederlassung Rhein-Ruhr|51.479|6.794
47303|HUK-Coburg|51.431|6.763
47305|Targobank AG Zahlungsverkehr|51.432|6.776
47439|Stadt Moers|51.453|6.629
47441|Moers|51.446|6.640
47443|Moers|51.454|6.668
47445|Moers|51.450|6.650
47447|Moers|51.450|6.650
47475|Kamp-Lintfort|51.505|6.546
47493|Michael Schiffer GmbH & Co. Druck KG|51.544|6.597
47495|Rheinberg|51.547|6.595
47504|Stadt Neukirchen-Vluyn|51.442|6.555
47506|Neukirchen-Vluyn|51.450|6.550
47509|Rheurdt|51.467|6.467
47526|Bau-und Liegenschaftsbetrieb NRW Zentrale|51.251|6.796
47533|Kleve|51.788|6.139
47546|Kalkar|51.739|6.291
47551|Bedburg-Hau|51.767|6.167
47559|Kranenburg|51.783|6.017
47574|Goch|51.679|6.159
47589|Uedem|51.665|6.274
47608|Geldern|51.519|6.324
47623|Kevelaer|51.583|6.241
47624|Kevelaer|51.583|6.250
47625|Kevelaer|51.583|6.250
47626|Kevelaer|51.583|6.250
47627|Kevelaer|51.583|6.250
47638|Straelen|51.442|6.266
47647|Kerken|51.450|6.367
47652|Weeze|51.627|6.198
47661|Issum|51.533|6.433
47665|Sonsbeck|51.607|6.379
47669|Wachtendonk|51.397|6.292
47789|Versa Distanzhandel GmbH|54.768|9.442
47791|Reklame Center|51.292|6.520
47792|Stadtverwaltung Krefeld|51.335|6.552
47795|Helios Klinikum Krefeld|51.321|6.566
47796|Agentur für Arbeit Krefeld|51.329|6.574
47798|Krefeld|51.331|6.562
47799|Krefeld|51.332|6.572
47800|Krefeld|51.343|6.595
47802|Krefeld|51.333|6.568
47803|Krefeld|51.352|6.550
47804|Krefeld|51.304|6.503
47805|Krefeld|51.325|6.580
47807|Krefeld|51.304|6.590
47809|Krefeld|51.328|6.616
47829|Krefeld|51.355|6.637
47839|Krefeld|51.376|6.509
47875|Stadt Willich|51.250|6.478
47877|Willich|51.264|6.547
47904|PORTICA GmbH Marketing Support|51.363|6.429
47906|Kempen|51.364|6.419
47918|Tönisvorst|51.321|6.494
47929|Grefrath|51.336|6.341
48079|Münster|51.960|7.631
48084|Landwirtschaftsverlag GmbH|51.906|7.652
48108|Landwirtschaftskammer Westfalen-Lippe Institutszentrum|51.987|7.634
48119|Westdeutsche Lotterie GmbH&Co OHG|51.953|7.620
48121|innogy SE|51.931|7.591
48122|HUK-Coburg|51.954|7.631
48123|Bahn-BKK PostCenter|51.955|7.631
48124|Oberfinanzdirektion|51.948|7.641
48125|Deutsche Rentenversicherung Westfalen|51.978|7.638
48126|LVM Versicherungen|51.949|7.614
48127|Stadt Münster|51.961|7.629
48128|Bezirksregierung Münster|51.961|7.625
48129|UKM Universitätsklinikum Münster|51.961|7.601
48130|Westdeutsche Landesbausparkasse|51.959|7.614
48131|Westfälische Provinzial Versicherung der Sparkassen|51.991|7.621
48132|Westdeutsche Blindenhörbücherei e.V.|51.924|7.562
48133|Landschaftsverband Westfalen-Lippe|51.962|7.636
48134|NRW.Bank|51.962|7.636
48135|Unfallkasse Nordrhein-Westfalen Regionaldirektion Münster|51.960|7.628
48136|DZ HYP AG|51.950|7.633
48137|Deutsche Post AG Direkt Marketing Center Münster|51.939|7.624
48138|Agentur für Arbeit Münster|51.935|7.653
48139|Volksbank im Münsterland eG|51.964|7.628
48140|Deutsche Post AG Niederlassung BRIEF Münster|52.137|7.558
48141|Landesbetrieb NRW Straßenbau NL Münster|51.967|7.635
48143|Münster|51.960|7.631
48145|Münster|51.967|7.633
48147|Münster|51.986|7.648
48149|Münster|51.972|7.607
48151|Münster|51.951|7.618
48153|Münster|51.927|7.631
48155|Münster|51.960|7.635
48157|Münster|52.000|7.689
48159|Münster|51.992|7.612
48161|Münster|51.947|7.545
48163|Münster|51.918|7.572
48165|Münster|51.903|7.639
48167|Münster|51.916|7.711
48172|DB Regionalbahn Westfalen RAN Team Westfalen|51.959|7.635
48229|Deutsche Reiterliche Vereinigung e.V.|51.974|7.992
48231|Warendorf|51.951|7.988
48249|Dülmen|51.831|7.281
48268|Greven|52.094|7.594
48282|Emsdetten|52.173|7.528
48291|Telgte|51.980|7.783
48301|Nottuln|51.933|7.350
48308|Senden|51.856|7.483
48317|Drensteinfurt|51.795|7.738
48324|Sendenhorst|51.856|7.788
48329|Havixbeck|51.983|7.417
48336|Sassenberg|51.992|8.041
48341|Altenberge|52.050|7.467
48346|Ostbevern|52.040|7.842
48351|Everswinkel|51.926|7.847
48356|Nordwalde|52.083|7.483
48361|Beelen|51.929|8.111
48366|Laer|52.056|7.358
48369|Saerbeck|52.174|7.634
48416|Agentur für Arbeit Rheine|52.269|7.416
48427|apetito AG|52.278|7.447
48429|Rheine|52.287|7.444
48431|Rheine|52.277|7.432
48432|Rheine|52.267|7.444
48455|Bad Bentheim|52.301|7.158
48465|Suddendorf|52.323|7.222
48477|Hörstel|52.298|7.584
48480|Schapen|52.400|7.467
48485|Neuenkirchen|52.245|7.372
48488|Emsbüren|52.400|7.300
48493|Wettringen|52.209|7.319
48496|Hopsten|52.382|7.602
48499|Salzbergen|52.326|7.431
48522|Euregioklinik GmbH|52.433|7.065
48525|Agentur für Arbeit Nordhorn|52.432|7.061
48527|Nordhorn|52.449|7.052
48529|Nordhorn|52.415|7.077
48531|Nordhorn|52.452|7.106
48563|Kreis Steinfurt|52.150|7.335
48565|Steinfurt|52.150|7.337
48596|Bosch Textil GmbH|52.208|7.058
48599|Gronau (Westfalen)|52.201|7.041
48607|Ochtrup|52.208|7.190
48612|Horstmar|52.081|7.305
48619|Heek|52.117|7.100
48624|Schöppingen|52.100|7.233
48629|Metelen|52.144|7.213
48649|Agentur für Arbeit Coesfeld|51.949|7.168
48651|O.I.L. Vertriebsgesellschaft mbH|51.943|7.169
48653|Coesfeld|51.944|7.168
48681|Sparkasse Westmünsterland|52.076|7.008
48683|Ahaus|52.092|6.974
48691|Vreden|52.038|6.828
48702|Bernhard Hollweg KG Elektrogroßhandlung|51.991|6.916
48703|Stadtlohn|51.994|6.919
48712|Gescher|51.954|7.005
48720|Rosendahl|52.017|7.217
48727|Billerbeck|51.978|7.293
48734|Reken|51.832|7.035
48739|Legden|52.033|7.100
49068|Agentur für Arbeit Osnabrück|52.267|8.046
49070|Intan Abo-Service GmbH & Co. KG|52.266|8.017
49074|Osnabrück|52.274|8.052
49076|Osnabrück|52.283|7.949
49078|Osnabrück|52.265|8.010
49080|Osnabrück|52.249|8.037
49082|Osnabrück|52.244|8.061
49084|Osnabrück|52.267|8.072
49086|Osnabrück|52.289|8.089
49088|Osnabrück|52.267|8.050
49090|Osnabrück|52.298|8.013
49101|Bridgetec GmbH & Co. KG|52.265|8.060
49124|Georgsmarienhütte|52.203|8.045
49134|Wallenhorst|52.350|8.017
49143|Bissendorf|52.233|8.167
49152|Bad Essen|52.318|8.413
49163|Bohmte|52.367|8.317
49170|Hagen am Teutoburger Wald|52.209|7.921
49176|Hilter am Teutoburger Wald|52.164|8.147
49179|Ostercappeln|52.350|8.233
49186|Bad Iburg|52.155|8.042
49191|Belm|52.300|8.133
49195|Sanicare-Apotheke BS-Apotheken OHG|52.098|8.097
49196|Bad Laer|52.100|8.083
49201|Dissen am Teutoburger Wald|52.117|8.200
49205|Hasbergen|52.237|7.961
49213|Ultra Pharm|52.090|8.174
49214|Bad Rothenfelde|52.117|8.167
49219|Glandorf|52.085|7.999
49324|Melle|52.198|8.339
49326|Melle|52.200|8.350
49328|Melle|52.200|8.350
49356|Diepholz|52.608|8.370
49374|Agentur für Arbeit Vechta|52.721|8.277
49375|Justizvollzugsanstalt Vechta Fachbereich Finanzen|52.727|8.287
49377|Vechta|52.726|8.286
49393|Lohne (Oldenburg)|52.659|8.225
49401|Damme|52.522|8.198
49406|Eydelstedt|52.710|8.547
49413|Dinklage|52.662|8.124
49419|Wagenfeld|52.550|8.583
49424|Goldenstedt|52.788|8.432
49429|Visbek|52.833|8.317
49434|Neuenkirchen-Vörden|52.517|8.067
49439|Steinfeld (Oldenburg)|52.586|8.216
49447|ZF Lemförder GmbH|52.441|8.336
49448|Stemshorn|52.467|8.379
49451|Holdorf|52.583|8.117
49453|Dickel|52.613|8.481
49456|Bakum|52.741|8.195
49457|Drebber|52.650|8.433
49459|Lembruch|52.533|8.350
49475|Karl Schäfer & Co. GmbH|52.273|7.718
49477|Ibbenbüren|52.260|7.713
49479|Ibbenbüren|52.267|7.733
49492|Westerkappeln|52.317|7.883
49497|Mettingen|52.317|7.783
49504|Lotte|52.283|7.917
49509|Recke|52.369|7.721
49523|Stadtsparkasse Lengerich|52.189|7.851
49525|Lengerich|52.187|7.860
49536|Lienen|52.150|7.983
49541|Berg-Apotheke Apotheker P.-Christoph Dörr e. K.|52.263|7.781
49545|Tecklenburg|52.220|7.814
49549|Ladbergen|52.133|7.750
49562|Allgemeine Ortskrankenkasse für Niedersachsen Regionaldirektion Bramsche|52.407|7.985
49565|Bramsche|52.409|7.973
49577|Eggermühlen|52.567|7.833
49584|Fürstenau|52.517|7.677
49586|Merzen|52.450|7.836
49593|Bersenbrück|52.552|7.948
49594|Alfhausen|52.500|7.950
49596|Gehrde|52.577|8.003
49597|Rieste|52.483|8.017
49599|Voltlage|52.433|7.750
49609|Deutsche Post AG Filialbezirksleitung Quakenbrück|52.674|7.955
49610|Quakenbrück|52.675|7.950
49624|Löningen|52.737|7.758
49626|Berge|52.603|7.739
49632|Essen (Oldenburg)|52.700|7.917
49635|Badbergen|52.633|7.983
49637|Menslage|52.683|7.817
49638|Nortrup|52.615|7.861
49659|LANDKREIS CLOPPENBURG|52.847|8.042
49661|Cloppenburg|52.847|8.045
49681|Garrel|52.950|8.017
49685|Emstek|52.833|8.150
49688|Lastrup|52.795|7.867
49691|Beckermann Küchen GmbH|52.803|8.120
49692|Cappeln (Oldenburg)|52.817|8.117
49696|Molbergen|52.851|7.972
49699|Lindern (Oldenburg)|52.850|7.783
49716|Meppen|52.691|7.291
49733|Haren|52.789|7.184
49740|Haselünne|52.674|7.485
49744|Geeste|52.600|7.267
49751|Spahnharrenstätte|52.860|7.517
49757|Werlte|52.850|7.683
49762|Sustrum|52.892|7.308
49767|Twist|52.656|7.106
49770|Herzlake|52.668|7.591
49774|Lähden|52.745|7.570
49777|Klein Berßen|52.772|7.462
49779|Niederlangen|52.854|7.274
49801|EMP Merchandising Handelsgesellschaft|52.488|7.325
49803|Preussag Energie GmbH|52.523|7.314
49808|Lingen|52.514|7.313
49809|Lingen|52.522|7.328
49811|Lingen|52.517|7.317
49824|Emlichheim|52.617|6.850
49828|Georgsdorf|52.533|6.967
49832|Andervenne|52.487|7.500
49835|Wietmarschen|52.518|7.134
49838|Handrup|52.565|7.532
49843|Gölenkamp|52.500|6.883
49844|Bawinkel|52.600|7.400
49846|Hoogstede|52.583|6.950
49847|Itterbeck|52.506|6.803
49849|Wilsum|52.533|6.850
50123|Deutsche Rentenversicherung Knappschaft Bahn-See GST Bergheim|50.950|6.641
50124|Erftkreis Der Landrat|50.951|6.632
50126|Bergheim|50.956|6.635
50127|Bergheim|50.941|6.663
50129|Bergheim|50.974|6.679
50169|Kerpen|50.875|6.744
50170|Kerpen|50.896|6.683
50171|Kerpen|50.879|6.694
50181|Bedburg|50.993|6.571
50189|Elsdorf|50.937|6.568
50226|Frechen|50.915|6.812
50259|Pulheim|51.000|6.806
50318|Agentur für Arbeit Brühl|50.828|6.895
50319|Marienhospital|50.828|6.902
50321|Brühl|50.829|6.905
50351|InfraServ GmbH & Co. Knapsack KG|50.881|6.889
50354|Hürth|50.871|6.868
50374|Erftstadt|50.815|6.794
50387|Basell Polyolefine GmbH Werk Wesseling|50.820|6.982
50389|Wesseling|50.827|6.975
50399|Großannahmestelle BZ Köln West|50.921|6.836
50411|AachenMünchener Versicherung AG|50.947|6.947
50412|Generali Deutschland Versicherung AG|50.947|6.947
50413|Ford Bank Niederlassung der FCE Bank plc|50.944|6.887
50414|AachenMünchener Lebensversicherung AG|50.947|6.947
50415|Wahl Finance|50.916|6.865
50416|RWE Power AG|50.923|6.877
50417|Deutsche Post AG Niederl. Rentenservice|50.941|6.890
50418|Deutsche Post AG Niederlassung Köln (Paket)|50.886|6.923
50419|Deutsche Post AG Niederlassung BRIEF Köln West|50.921|6.836
50421|HUK-Coburg|50.942|6.947
50422|Daihatsu Versicherungsdienst|50.916|6.865
50423|AdvoCard Rechtschutzversicherung Aktiengesellschaft|53.601|10.027
50424|COSMOS Lebensversicherungs-AG|49.232|7.007
50425|Generali Deutschland Holding AG|50.942|6.953
50426|Apotheke LUX 99 Abt. Deutsche Internet Apotheke|50.869|6.879
50427|Zurich Service GmbH|50.935|6.978
50428|REWE Zentralfinanz eG|50.946|6.959
50569|Lanxess AG|50.935|6.978
50574|Familienkasse Nordrhein-Westfalen-Nord|50.922|6.935
50575|Agentur für Arbeit Köln|50.982|6.896
50576|Generali Schadenservice-Center Köln|50.934|6.940
50579|Generali Versicherung|50.934|6.940
50580|HDI AG|50.944|6.973
50581|Generali Deutschland Schadenmanagement GmbH|50.947|6.950
50582|DHL Freight GmbH SSC Accounting Kreditorenbuchhaltung|51.520|7.458
50583|ENVIVAS Krankenversicherung AG|50.947|6.950
50585|Atradius Kreditversicherung|50.939|6.978
50586|BERLIN-KÖLNISCHE VERSICHERUNGEN|50.916|6.939
50587|Deutsche Bank AG|50.943|6.955
50588|Deutsche Post AG, SSC Accouting Kreditorenbuchhaltung|50.944|6.954
50589|Deutsche Post AG SSC Acc Abt. Faktura / Reklamationsmanagement|50.944|6.954
50590|EXPRESS|50.965|6.969
50591|Allianz ONE-Business Solutions GmbH O-RE-KL-GEBS|50.944|6.942
50592|AXA Colonia Krankenversicherung AG|50.965|7.053
50593|Central Krankenversicherung AG|50.947|6.947
50594|DKV AG|50.938|6.872
50595|Europa Versicherungen AG|50.937|6.922
50596|AKB Autobörse AG|50.941|6.938
50598|Gothaer Versicherungen|50.915|6.940
50600|Westdeutscher Rundfunk Köln|50.940|6.951
50602|Kreissparkasse KSK KÃ¶ln|50.937|6.947
50603|Rewe-Zentral-AG|50.946|6.959
50604|Sparkasse Köln Bonn|50.935|6.941
50605|Stadt Köln Stadthaus|50.939|6.982
50606|VPV Lebensversicherung-AG|50.944|6.952
50607|Deutsche Postbank AG Niederlassung Köln|50.944|6.955
50657|Zürich-Agrippina AG|50.955|6.968
50658|Finanzamt Köln-Nord|50.956|6.953
50661|AachenMünchener Versicherung AG|50.947|6.947
50662|OVB Vermögensberatung AG|50.932|6.957
50663|Landschaftsverband Rheinland|50.926|6.982
50664|Atos Origin GmbH|50.927|6.979
50667|Köln|50.939|6.955
50668|Köln|50.950|6.963
50670|Köln|50.950|6.950
50672|Köln|50.944|6.936
50674|Köln|50.933|6.934
50676|Köln|50.931|6.953
50677|Köln|50.921|6.951
50678|Köln|50.923|6.963
50679|Köln|50.937|6.978
50725|Ford Werke GmbH|51.005|6.960
50726|Kaufhof AG|50.980|6.944
50727|bauer druck Köln KG|51.001|6.950
50728|Bundesverwaltungsamt|50.970|6.971
50729|DEVK Versicherungen|50.958|6.975
50730|Versorgungsamt Köln|50.965|6.984
50733|Köln|50.964|6.954
50735|Köln|50.990|6.962
50737|Köln|50.992|6.933
50739|Köln|50.981|6.921
50765|Köln|51.020|6.868
50767|Köln|51.003|6.885
50769|Köln|51.046|6.876
50819|Smyths Toys Deutschland SE & Co. KG|50.958|6.891
50820|A. Nattermann & Cie. GmbH|50.977|6.859
50823|Köln|50.951|6.926
50825|Köln|50.954|6.910
50827|Köln|50.967|6.900
50829|Köln|50.975|6.871
50855|IKK classic|50.929|6.844
50858|Köln|50.924|6.856
50859|Köln|50.953|6.833
50919|Deutsche Post AG Direkt Marketing Center|50.941|6.890
50922|Landgericht KÃ¶ln|50.922|6.936
50924|Evang. Klinikum Köln Weyertal|50.927|6.925
50925|Finanzamt Köln-West|50.939|6.924
50926|Felix Böttcher GmbH & Co.KG|50.924|6.921
50927|Deutsche Sporthochschule|50.941|6.886
50928|Arbeiter-Samariter Bund|50.913|6.918
50931|Köln|50.932|6.918
50933|Köln|50.943|6.876
50935|Köln|50.922|6.896
50937|Köln|50.916|6.921
50939|Köln|50.908|6.925
50960|BG Energie Textil Elektro Medienerzeugnisse ( BG ETEM)|50.909|6.975
50962|BG Energie Textil Elektro Medienerzeugnisse ( BG ETEM)|50.909|6.975
50963|Creditreform Köln Haan, Klöcker, v. Padberg KG|50.904|6.962
50964|Bundesamt für Familie und zivilgesellschaftliche Aufgaben|50.942|6.982
50965|UNICEF Deutschland|50.916|6.941
50966|BARMER|50.936|6.949
50968|Köln|50.903|6.965
50969|Köln|50.904|6.939
50996|Köln|50.883|6.990
50997|Köln|50.864|6.951
50999|Köln|50.875|7.020
51057|Deutz AG|50.954|6.991
51058|Kliniken der Stadt KÃ¶ln Zentralverwaltung|50.967|7.020
51059|AXA Versicherung AG|50.965|7.053
51061|Köln|50.994|7.003
51063|Köln|50.968|7.005
51065|Köln|50.955|7.012
51067|Köln|50.966|7.042
51069|Köln|50.992|7.054
51101|Polizeipräsidium Köln|50.940|7.016
51103|Köln|50.942|7.017
51105|Köln|50.919|6.997
51107|Köln|50.924|7.090
51109|Köln|50.945|7.070
51139|Finanzamt Köln-Porz|50.883|7.061
51140|Bundeswehr Kasernenbereich WAHN-Zentrale Post- und Kurierstelle|50.909|7.058
51141|Kaufhof Warenhaus AG ZAL/DL Porz|50.914|7.067
51143|Köln|50.860|7.036
51145|Köln|50.882|7.080
51147|Köln|50.869|7.107
51149|Köln|50.906|7.041
51169|Deutsche Post AG Nachsendezentrum Köln Ost|50.911|7.047
51170|HUMBOLDT WEDAG Coal & Minerals Technology GmbH|50.913|7.050
51171|AXA Versicherung AG (Colonia)|50.965|7.053
51172|Axa Lebensversicherung AG|50.965|7.053
51173|AXA Service AG (Corona GmbH)|50.965|7.053
51174|Postbank Easy Trade AG|50.913|7.053
51175|ASSTEL ProKunde Versicherungskonzepte GmbH|50.916|6.939
51178|Deutsche Post AG Rücksendezentrum Köln|50.911|7.047
51221|AdmiralDirekt.de GmbH|50.917|7.050
51222|Postbank Niederlassung Köln|50.913|7.053
51365|Covestro AG|51.014|6.988
51366|Bayer HealthCare Deutschland AG|51.014|6.988
51367|Finanzamt Leverkusen|51.067|7.017
51369|LANXESS AG|51.014|6.988
51370|Finanzamt Leverkusen|51.033|7.017
51371|Leverkusen|51.065|6.959
51373|Leverkusen|51.031|6.990
51375|Leverkusen|51.033|7.052
51377|Leverkusen|51.051|7.063
51379|Leverkusen|51.066|7.004
51381|Leverkusen|51.050|7.017
51399|Burscheid|51.085|7.114
51424|TechnologiePark Bergisch Gladbach Verwaltungs GmbH|50.961|7.184
51425|Verwaltungs-Berufsgenossenschaft|50.964|7.153
51427|Bergisch Gladbach|50.952|7.111
51429|Bergisch Gladbach|50.965|7.182
51462|Bastei-Verlag Gustav H. Lübbe GmbH & Co.|50.986|7.131
51463|Agentur für Arbeit Bergisch Gladbach|50.986|7.134
51465|Bergisch Gladbach|50.989|7.129
51467|Bergisch Gladbach|51.009|7.105
51469|Bergisch Gladbach|50.985|7.114
51489|Soennecken eG|50.965|7.328
51491|Overath|50.933|7.284
51503|Rösrath|50.896|7.182
51515|Kürten|51.050|7.267
51519|Odenthal|51.033|7.117
51545|Waldbröl|50.876|7.617
51570|Windeck|50.791|7.568
51578|Kierdorf-Inkasso|50.929|7.761
51580|Reichshof|50.928|7.643
51588|Nümbrecht|50.904|7.541
51597|Morsbach|50.867|7.728
51598|Friesenhagen|50.904|7.810
51641|Stadtverwaltung Gummersbach|51.027|7.568
51643|Gummersbach|51.014|7.572
51645|Gummersbach|51.001|7.569
51647|Gummersbach|51.033|7.550
51674|Wiehl|50.950|7.551
51688|Wipperfürth|51.116|7.399
51700|Stiftung Missionswerk Werner Heukelbach|51.027|7.690
51702|Bergneustadt|51.025|7.656
51709|Marienheide|51.083|7.531
51766|Engelskirchen|50.989|7.414
51777|Christkindspostamt|50.984|7.410
51789|Lindlar|51.020|7.378
52028|Agentur für Arbeit Aachen|50.812|6.061
52045|HUK-Coburg|50.772|6.085
52046|Chocoladefabriken Lindt & Sprüngli GmbH|50.785|6.068
52047|BIG direkt gesund|50.777|6.131
52049|Allianz Vers. AG|50.772|6.089
52053|Pro-Idee GmbH & Co. KG|50.781|6.133
52054|AachenMünchener Versicherung Aktiengesellschaft Direktion|50.770|6.086
52055|Junghans Wollversand GmbH & Co. KG|50.781|6.133
52056|RWTH Aachen|50.777|6.078
52057|Universitätsklinikum der RWTH Aachen|50.776|6.042
52058|Stadtverwaltung|50.776|6.083
52059|Sparkasse Aachen|50.774|6.088
52060|Technische Schule Landsysteme Körner Kaserne|50.762|6.143
52062|Aachen|50.776|6.087
52064|Aachen|50.768|6.076
52066|Aachen|50.756|6.091
52068|Aachen|50.779|6.109
52070|Aachen|50.788|6.104
52072|Aachen|50.803|6.063
52074|Aachen|50.748|6.048
52076|Aachen|50.717|6.148
52078|Aachen|50.762|6.138
52080|Aachen|50.779|6.164
52081|Elegance GmbH & Co. KG|50.792|6.107
52084|AMB Generali Schadenmanagement GmbH|50.771|6.089
52090|StädteRegion Aachen|50.769|6.098
52099|Grünenthal GmbH|50.767|6.149
52101|Deutsche Post AG Direkt Marketing Center Aachen|50.791|6.062
52115|knpbmedia b.v.|50.861|6.081
52134|Herzogenrath|50.869|6.093
52146|Würselen|50.818|6.135
52152|Simmerath|50.600|6.300
52156|Monschau|50.555|6.240
52159|Roetgen|50.650|6.200
52220|Sekurit Saint-Gobain Deutschland GmbH + Co.KG|50.776|6.227
52222|Stolberg (Rheinland)|50.778|6.221
52223|Stolberg (Rheinland)|50.732|6.210
52224|Stolberg (Rheinland)|50.740|6.288
52249|Eschweiler|50.819|6.272
52348|GKD-Gebr. Kufferath AG|50.803|6.478
52349|Düren|50.801|6.479
52351|Düren|50.809|6.498
52353|Düren|50.829|6.462
52355|Düren|50.791|6.466
52372|Kreuzau|50.747|6.491
52379|Langerwehe|50.817|6.350
52382|Niederzier|50.883|6.467
52385|Nideggen|50.693|6.484
52388|Nörvenich|50.806|6.639
52391|Vettweiß|50.733|6.600
52393|Hürtgenwald|50.717|6.367
52396|Heimbach|50.637|6.469
52399|Merzenich|50.827|6.525
52425|Forschungszentrum Jülich GmbH|50.901|6.397
52426|Heinrich-Heine-Universität Institut für Enzymtechnologie|50.904|6.388
52428|Jülich|50.922|6.363
52441|Linnich|50.980|6.271
52445|Titz|51.006|6.425
52457|Aldenhoven|50.900|6.283
52459|Inden|50.843|6.360
52475|Trommsdorff GmbH & Co. KG|50.878|6.183
52477|Alsdorf|50.877|6.164
52499|Baesweiler|50.910|6.189
52509|St. Elisabeth Krankenhaus|50.966|6.121
52511|Geilenkirchen|50.968|6.118
52523|BIS Hilma GmbH|51.059|6.108
52525|Waldfeucht|51.065|6.044
52531|Übach-Palenberg|50.918|6.123
52538|Gangelt|51.007|5.964
53094|Bundesamt für Justiz|50.726|7.111
53095|Verlag Norman Rentrop|50.679|7.160
53096|Zurich Gruppe Deutschland|50.728|7.096
53099|Bundesministerium der Verteidigung|50.705|7.046
53100|General-Anzeiger Bonn GmbH|50.739|7.056
53102|Berufsgenossenschaft Handel und Warenlogistik (BGHW)|50.708|7.113
53103|Stadtverwaltung|50.737|7.095
53104|Agentur für Arbeit Bonn|50.712|7.060
53105|Eaton Industries GmbH|50.731|7.103
53106|Bundesverband der Volks- und Raiffeisenbanken|50.717|7.123
53107|Bundesministerium für Wirtschaft und Energie|50.720|7.060
53108|Carl Knauber Holding GmbH & Co. KG|50.741|7.080
53109|Streitkräfteamt|50.740|7.101
53110|Deutsche Welle|50.716|7.128
53111|Bonn|50.736|7.100
53113|Bonn|50.723|7.107
53115|Bonn|50.727|7.085
53117|Bonn|50.761|7.063
53119|Bonn|50.743|7.059
53121|Bonn|50.732|7.058
53123|Bonn|50.711|7.049
53125|Bonn|50.733|7.100
53127|Bonn|50.711|7.067
53129|Bonn|50.721|7.107
53160|Aktion Mensch|50.705|7.141
53168|Bundesanstalt für Landwirtschaft und Ernährung|50.673|7.183
53169|Telekom Deutschland GmbH Segment Geschäftskunden|50.735|7.072
53170|Deutscher Bundeswehrverband e.V.|50.699|7.141
53171|Deutsche Telekom Kundenservice GmbH|50.711|7.126
53173|Bonn|50.690|7.167
53175|Bonn|50.697|7.142
53177|Bonn|50.681|7.155
53179|Bonn|50.665|7.182
53221|Bundeszentralamt für Steuern|50.745|7.125
53222|Kautex Textron GmbH & Co. KG|50.743|7.125
53223|SER Solutions Deutschland GmbH|50.719|7.152
53225|Bonn|50.746|7.129
53227|Bonn|50.725|7.155
53229|Bonn|50.732|7.185
53241|Postbank eine Niederlassung der Deutsche Bank AG|50.719|7.117
53243|Postbank eine Niederlassung der Deutsche Bank AG|50.719|7.117
53245|Postbank eine Niederlassung der Deutsche Bank AG|50.719|7.117
53247|Deutsche Post AG Kundenservice|50.716|7.130
53248|Kundenservice Paket|50.712|7.135
53249|HUK-Coburg|50.724|7.064
53250|Deutsche Post AG Zentrale|50.716|7.130
53251|Deutsche Post AG Bewerberservice|50.716|7.130
53252|Volksbank Köln Bonn eG|50.705|7.141
53253|Deutsche Post AG Niederlassung Betrieb Bonn|50.828|7.099
53254|Deutsche Post EuroExpress Deutschland GmbH & Co. OHG|50.716|7.130
53255|Deutsche Bank 24|50.757|7.091
53262|Deutsche Telekom AG|50.711|7.126
53284|Infas-Institut fÃ¼r angewandte Sozialwissenschaft GmbH|50.716|7.128
53285|Zurich Service GmbH|50.728|7.096
53286|Zurich Service GmbH|50.728|7.096
53287|Zurich Service GmbH|50.728|7.096
53288|Zurich Service GmbH|50.728|7.096
53289|ADAC Autoversicherungs AG c/o Allianz Deutschland AG|48.154|11.589
53330|Stadtverwaltung|50.758|7.005
53332|Bornheim|50.763|6.991
53338|Schlumberger GmbH & Co. KG|50.638|7.023
53340|Meckenheim|50.624|7.029
53343|Wachtberg|50.633|7.100
53347|Alfter|50.733|7.017
53357|Raiffeisenbank eG|50.628|6.950
53359|Rheinbach|50.626|6.949
53423|Stadtverwaltung Remagen|50.566|7.248
53424|Remagen|50.579|7.227
53426|Dedenbach|50.495|7.177
53455|HARIBO GmbH & Co. KG|50.571|7.093
53470|H.-J. Brogsitter Consulting, Management- u. Handelsgesellschaft mbH|50.552|7.054
53474|Bad Neuenahr-Ahrweiler|50.543|7.111
53489|Sinzig|50.544|7.246
53498|Waldorf|50.483|7.267
53501|Grafschaft|50.583|7.067
53505|Kalenborn|50.536|6.970
53506|Ahrbrück|50.483|7.002
53507|Dernau|50.533|7.050
53508|Mayschoß|50.521|7.017
53518|Adenau|50.367|6.930
53520|Insul|50.405|6.889
53533|Eichenbach|50.408|6.825
53534|Hoffeld|50.360|6.867
53539|Kirsbach|50.308|6.893
53545|Linz am Rhein|50.572|7.280
53547|Dattenberg|50.567|7.416
53557|Bad Hönningen|50.517|7.312
53560|Vettelschoß|50.617|7.350
53562|Sankt Katharinen|50.583|7.383
53567|Asbach|50.677|7.406
53572|Unkel|50.598|7.234
53577|Neustadt (Wied)|50.621|7.433
53578|Windhagen|50.641|7.354
53579|Erpel|50.583|7.233
53602|Birkenstock GmbH & Co. KG Zweigniederlassung Bad Honnef|50.632|7.221
53604|Bad Honnef|50.643|7.228
53619|Rheinbreitbach|50.617|7.233
53637|Dritte Welt-Shop|50.697|7.191
53639|Königswinter|50.703|7.258
53717|VR-Bank Rhein-Sieg|50.795|7.204
53718|Ahrens + Sieberz|50.794|7.276
53719|rhenag|50.795|7.206
53721|Siegburg|50.800|7.208
53754|Hochschule Bonn Rhein Sieg|50.768|7.186
53757|Sankt Augustin|50.775|7.197
53773|Hennef|50.776|7.283
53783|Eitorf|50.767|7.450
53797|Lohmar|50.839|7.214
53804|Much|50.875|7.354
53809|Ruppichteroth|50.844|7.484
53819|Neunkirchen-Seelscheid|50.867|7.325
53839|Gerflor MIPOLAM GmbH|50.818|7.148
53840|Troisdorf|50.815|7.172
53842|Troisdorf|50.819|7.119
53844|Troisdorf|50.801|7.127
53859|Niederkassel|50.815|7.038
53877|Deutsche Telekom AG Niederlassung Mönchengladbach T-Punkt Euskirchen|50.660|6.795
53879|Euskirchen|50.661|6.787
53881|Euskirchen|50.627|6.848
53884|Feldpostleitstelle Mechernich|50.587|6.651
53894|Mechernich|50.640|6.704
53902|Bad Münstereifel|50.557|6.764
53909|Zülpich|50.700|6.650
53913|Swisttal|50.700|6.917
53919|Weilerswist|50.753|6.846
53925|Kall|50.542|6.563
53937|Schleiden|50.529|6.477
53940|Hellenthal|50.441|6.436
53945|Blankenheim|50.433|6.650
53947|Nettersheim|50.494|6.629
53949|Dahlem|50.386|6.548
54187|Agentur für Arbeit Trier|49.771|6.670
54189|Westnetz GmbH Zentraler Rechnungseingang|49.749|6.619
54190|Deutsche Post AG Niederlassung BRIEF Trier|49.799|6.693
54286|Universität Trier|49.746|6.688
54287|Deutsche Telekom Niederlassung Trier|49.759|6.650
54290|Trier|49.754|6.639
54292|Trier|49.773|6.665
54293|Trier|49.750|6.633
54294|Trier|49.744|6.619
54295|Trier|49.750|6.633
54296|Trier|49.750|6.633
54298|Eisenach|49.850|6.567
54306|Kordel|49.833|6.633
54308|Langsur|49.724|6.499
54309|Newel|49.812|6.583
54310|Menningen|49.833|6.483
54311|Trierweiler|49.762|6.560
54313|Zemmer|49.900|6.700
54314|Hentern|49.617|6.683
54316|Ollmuth|49.679|6.717
54317|Gutweiler|49.722|6.758
54318|Mertesdorf|49.772|6.733
54320|Waldrach|49.746|6.745
54329|Konz|49.700|6.577
54331|Pellingen|49.692|6.589
54332|Wasserliesch|49.707|6.539
54338|Schweich|49.811|6.768
54340|Riol|49.825|6.833
54341|Fell|49.767|6.783
54343|Föhren|49.859|6.765
54344|Kenn|49.800|6.717
54346|Mehring|49.800|6.833
54347|Neumagen-Dhron|49.855|6.898
54349|Trittenheim|49.825|6.899
54411|Deuselbach|49.750|7.050
54413|Damflos|49.717|6.917
54421|Reinsfeld|49.692|6.892
54422|Börfink|49.650|7.015
54424|Gielert|49.750|7.000
54426|Neunkirchen|49.767|6.958
54427|Kell am See|49.633|6.822
54429|Mandern|49.625|6.775
54439|Merzkirchen|49.595|6.483
54441|Mannebach|49.633|6.550
54450|Freudenburg|49.544|6.533
54451|Irsch|49.605|6.596
54453|Nittel|49.650|6.450
54455|Serrig|49.575|6.574
54456|Tawern|49.658|6.500
54457|Wincheringen|49.609|6.426
54459|Wiltingen|49.659|6.593
54469|Moselland eG|49.918|7.066
54470|Graach|49.917|7.063
54472|Veldenz|49.886|7.062
54483|Kleinich|49.900|7.183
54484|Maring-Noviand|49.933|7.000
54486|Mülheim|49.913|7.019
54487|Wintrich|49.883|6.950
54492|Lösnich|49.967|7.017
54497|Morbach|49.809|7.056
54498|Piesport|49.886|6.917
54516|Flußbach|50.001|6.913
54518|Esch|49.940|6.833
54523|Hetzerath|49.892|6.783
54524|Klausen|49.900|6.883
54526|Landscheid|49.983|6.767
54528|Salmtal|49.933|6.850
54529|Spangdahlem|49.983|6.683
54531|Meerfeld|50.097|6.833
54533|Gransdorf|50.050|6.867
54534|Großlittgen|50.031|6.800
54536|Kröv|49.983|7.083
54538|Bengel|50.017|7.012
54539|Ürzig|49.979|7.006
54550|Daun|50.197|6.829
54552|Dockweiler|50.217|6.883
54558|Saxler|50.128|6.917
54567|Gerolsteiner Brunnen GmbH & Co. KG|50.241|6.660
54568|Gerolstein|50.222|6.660
54570|Meisburg|50.168|6.725
54574|Kopp|50.183|6.608
54576|Dohm-Lammersdorf|50.279|6.668
54578|Basberg|50.303|6.707
54579|Üxheim|50.350|6.750
54584|Feusdorf|50.344|6.600
54585|Esch|50.367|6.617
54586|Schüller|50.333|6.583
54587|Lissendorf|50.317|6.608
54589|Kerschenbach|50.350|6.517
54595|Watzerath|50.196|6.400
54597|Fleringen|50.160|6.450
54608|Winterscheid|50.233|6.292
54610|Büdesheim|50.217|6.550
54611|Hallschlag|50.357|6.430
54612|Lasel|50.117|6.483
54614|Dingdorf|50.155|6.433
54616|Winterspelt|50.217|6.217
54617|Lützkampen|50.133|6.167
54619|Sengerich|50.133|6.217
54634|Niederstedem|49.950|6.517
54636|Nattenheim|49.983|6.471
54646|Halsdorf|49.948|6.370
54647|Gondorf|49.975|6.637
54649|Lauperath|50.093|6.367
54655|Sankt Thomas|50.050|6.600
54657|Badem|50.017|6.617
54662|Herforst|49.950|6.650
54664|Hosten|49.900|6.617
54666|Irrel|49.845|6.457
54668|Peffingen|49.873|6.429
54669|Bollendorf|49.853|6.358
54673|Herbstmühle|50.017|6.250
54675|Ammeldingen an der Our|49.930|6.300
54687|Arzfeld|50.090|6.271
54689|Jucken|50.067|6.183
55097|HUK-Coburg|49.982|8.290
55098|Landesbank Baden-WÃ¼rttemberg / Rheinland-Pfalz|50.016|8.254
55099|Johannes-Gutenberg-UniversitÃ¤t|49.996|8.246
55100|ZDF Sendezentrum|49.964|8.206
55101|Universitätsmedizin der Johannes-Gutenberg-Universität Mainz|49.993|8.259
55116|Mainz|50.001|8.269
55118|Mainz|50.000|8.271
55120|Mainz|50.020|8.232
55122|Mainz|49.995|8.237
55124|Mainz|50.002|8.215
55126|Mainz|49.984|8.177
55127|Mainz|50.000|8.271
55128|Mainz|49.981|8.242
55129|Mainz|49.966|8.266
55130|Mainz|49.987|8.296
55131|Mainz|49.982|8.261
55146|Südwestrundfunk|50.004|8.247
55147|Agentur für Arbeit Mainz|49.997|8.255
55148|Deutsche Bundesbank Servicezentrum Außenwirtschaftsstatistik|49.995|8.228
55149|Familienkasse Rheinland-Pfalz-Saarland|49.997|8.255
55150|Deutsche Post AG Niederlassung BRIEF Mainz|49.961|8.253
55218|Ingelheim am Rhein|49.971|8.059
55232|Alzey|49.776|8.115
55234|Erbes-Büdesheim|49.726|8.121
55237|Flonheim|49.783|8.060
55239|Gau-Odernheim|49.785|8.194
55246|Mainz-Kostheim|50.005|8.313
55252|Mainz-Kastel|50.010|8.284
55257|Budenheim|50.017|8.167
55262|Heidesheim am Rhein|50.000|8.126
55263|Wackernheim|49.974|8.117
55266|Eckes-Granini Russland Holding GmbH 2. RHV|49.905|8.204
55268|Nieder-Olm|49.912|8.205
55270|Bubenheim|49.922|8.156
55271|Stadecken-Elsheim|49.912|8.125
55276|Dienheim|49.846|8.355
55278|Hahnheim|49.836|8.265
55283|Nierstein|49.870|8.336
55286|Wörrstadt|49.846|8.108
55288|Partenheim|49.827|8.130
55291|Saulheim|49.877|8.136
55294|Bodenheim|49.935|8.320
55296|Harxheim|49.905|8.273
55299|Nackenheim|49.915|8.339
55408|Alfa Metalcraft Corporation Handelsgesellschaft mbH|49.969|7.936
55409|Heilig Geist Hospital|49.968|7.912
55411|Bingen am Rhein|49.967|7.899
55413|Oberheimbach|50.025|7.800
55422|Bacharach|50.054|7.735
55424|Münster-Sarmsheim|49.943|7.894
55425|Waldalgesheim|49.950|7.833
55430|Oberwesel|50.108|7.717
55432|Damscheid|50.108|7.692
55435|Gau-Algesheim|49.957|8.016
55437|Ockenheim|49.922|8.031
55442|Roth|49.947|7.778
55444|Dörrebach|49.933|7.750
55450|Langenlonsheim|49.900|7.900
55452|Windesheim|49.908|7.857
55457|Horrweiler|49.900|7.950
55459|Grolsheim|49.904|7.950
55469|Belgweiler|49.983|7.533
55471|Fronhofen|49.983|7.483
55481|Maitzborn|49.950|7.392
55483|Kappel|49.917|7.333
55487|Laufersweiler|49.917|7.333
55490|Henau|49.883|7.472
55491|Niederweiler|49.900|7.280
55494|Liebshausen|50.017|7.633
55496|Argenthal|49.967|7.600
55497|Ellern|49.983|7.630
55499|Riesweiler|49.959|7.557
55538|Agentur für Arbeit Bad Kreuznach|49.841|7.867
55540|AVENA GmbH|49.839|7.859
55541|DEG Deutsche Elektro-Gruppe Elektrogroßgruppe GmbH|49.842|7.865
55543|Bad Kreuznach|49.837|7.865
55545|Bad Kreuznach|49.848|7.838
55546|Fürfeld|49.808|7.912
55559|Bretzenheim|49.878|7.896
55566|Bad Sobernheim|49.818|7.633
55568|Staudernheim|49.750|7.650
55569|Langenthal|49.817|7.596
55571|Odernheim am Glan|49.765|7.706
55576|Sprendlingen|49.867|7.967
55578|Gau-Weinheim|49.866|8.048
55583|Bad Münster am Stein-Ebernburg|49.812|7.845
55585|Niederhausen|49.792|7.799
55590|Meisenheim|49.707|7.668
55592|Jeckenbach|49.717|7.633
55593|Rüdesheim|49.850|7.817
55595|Sommerloch|49.867|7.730
55596|Oberstreit|49.800|7.717
55597|Wöllstein|49.817|7.975
55599|Stein-Bockenheim|49.800|7.967
55606|Königsau|49.809|7.493
55608|Bergen|49.792|7.408
55618|Simmertal|49.810|7.523
55619|Hennweiler|49.817|7.433
55621|Hundsbach|49.717|7.550
55624|Weitersbach|49.875|7.346
55626|Bundenbach|49.843|7.378
55627|Weiler bei Monzingen|49.800|7.560
55629|Seesbach|49.850|7.533
55743|Gerach|49.733|7.333
55756|Herrstein|49.783|7.333
55758|Hottenbach|49.783|7.304
55765|Birkenfeld|49.650|7.167
55767|Brücken|49.675|7.200
55768|Hoppstädten-Weiersbach|49.617|7.200
55774|Baumholder|49.649|7.397
55776|Rückweiler|49.600|7.267
55777|Eckersweiler|49.581|7.288
55779|Leitzweiler|49.600|7.233
56037|Deutsche Post AG Niederlassung BRIEF Koblenz|50.389|7.583
56040|AOK Rheinland-Pfalz / Saarland Die Gesundheitskasse|50.377|7.584
56048|Debeka BKK|50.373|7.555
56053|HUK-Coburg|50.359|7.586
56054|Debeka Bausparkasse|50.337|7.558
56055|Mittelrhein-Verlag GmbH|50.348|7.495
56056|Struktur- und Genehmigungsdirektion Nord|50.357|7.603
56057|Bundesamt für Ausrüstung, Informationst. u. Nutzung d. Bundeswehr (BAAINBw)|50.361|7.572
56058|Debeka Lebensversicherung AG, Hauptverwaltung|50.337|7.558
56059|EVM AG Privat- u. Geschäftskundenvertrieb|50.342|7.585
56060|Finanzamt Koblenz|50.359|7.568
56062|Landesamt fÃ¼r Finanzen|50.357|7.580
56063|Kreisverwaltung Mayen-Koblenz|50.357|7.590
56064|Industrie- u. Handelskammer|50.355|7.588
56065|Amt für Soziale Angelegenheiten|50.358|7.598
56066|Agentur für Arbeit Koblenz|50.359|7.572
56068|Koblenz|50.357|7.593
56070|Koblenz|50.385|7.574
56072|Koblenz|50.358|7.525
56073|Koblenz|50.359|7.581
56075|Koblenz|50.320|7.568
56076|Koblenz|50.350|7.600
56077|Koblenz|50.350|7.600
56078|Debeka Krankenversicherung Leistungszentrum|50.380|7.565
56079|CompuGroup Holding AG|50.387|7.579
56080|Deutsche Post AG Direkt Marketing Center|50.389|7.583
56112|Lahnstein|50.300|7.617
56128|Statistisches Landesamt|50.329|7.729
56129|Kreisverwaltung des Rhein-Lahn-Kreises|50.335|7.721
56130|Bad Ems|50.335|7.714
56132|Becheln|50.333|7.701
56133|Fachbach|50.333|7.683
56154|Boppard|50.231|7.590
56170|Bendorf|50.423|7.579
56179|Niederwerth|50.398|7.620
56182|Urbar|50.383|7.633
56191|Weitersburg|50.417|7.600
56203|Höhr-Grenzhausen|50.435|7.669
56204|Hillscheid|50.406|7.699
56206|Kammerforst|50.460|7.682
56218|Mülheim-Kärlich|50.385|7.499
56220|Bassenheim|50.411|7.517
56235|Ransbach-Baumbach|50.468|7.715
56237|Wittgert|50.477|7.667
56242|Quirnbach|50.521|7.750
56244|Niedersayn|50.539|7.815
56249|Herschbach|50.583|7.733
56253|Treis-Karden|50.172|7.302
56254|Müden|50.190|7.355
56269|Dierdorf|50.555|7.673
56271|Isenburg|50.577|7.682
56276|Stebach|50.508|7.642
56281|Hungenroth|50.150|7.583
56283|Morshausen|50.183|7.492
56288|Michelbach|50.067|7.450
56290|Dommershausen|50.106|7.400
56291|Utzenhain|50.117|7.581
56294|Kalt|50.267|7.352
56295|Kerben|50.310|7.367
56299|Ochtendung|50.350|7.383
56305|Puderbach|50.614|7.561
56307|Harschbach|50.583|7.600
56316|Raubach|50.575|7.625
56317|Urbach|50.571|7.567
56321|Brey|50.277|7.622
56322|Spay|50.259|7.648
56323|Waldesch|50.283|7.550
56329|Sankt Goar|50.149|7.707
56330|Kobern-Gondorf|50.302|7.456
56332|Hatzenport|50.252|7.450
56333|Winningen|50.317|7.517
56335|Neuhäusel|50.384|7.710
56337|Simmern|50.381|7.728
56338|Braubach|50.274|7.645
56340|Osterspai|50.244|7.647
56341|Kamp-Bornhofen|50.231|7.604
56346|Sankt Goarshausen|50.183|7.683
56348|Dahlheim|50.138|7.742
56349|Kaub|50.088|7.761
56355|Winterwerb|50.217|7.835
56357|Niederbachheim|50.206|7.800
56368|Roth|50.267|7.942
56370|Biebrich|50.276|7.964
56377|Misselberg|50.311|7.785
56379|Sulzbach|50.333|7.853
56407|Agentur für Arbeit Montabaur|50.438|7.835
56409|Haushaltprodukte GmbH|50.437|7.829
56410|Montabaur|50.436|7.823
56412|Untershausen|50.404|7.856
56414|Dreikirchen|50.483|7.948
56422|Wirges|50.472|7.798
56424|Ebernhahn|50.473|7.837
56427|Siershahn|50.486|7.780
56428|Dernbach (Westerwald)|50.467|7.783
56456|G. Koch GmbH & Co.|50.559|7.975
56457|Halbs|50.583|7.975
56459|Rothenbach|50.559|7.933
56462|Höhn|50.617|7.983
56469|Verbandsgemeindeverwaltung|50.652|7.951
56470|Bad Marienberg|50.650|7.950
56472|Nisterau|50.646|7.975
56476|AMAZON Logistik GmbH|50.846|9.678
56477|Zehnhausen bei Rennerod|50.646|8.075
56479|Neustadt (Westerwald)|50.623|8.075
56560|Agentur für Arbeit Neuwied|50.428|7.466
56562|Winkler + Dünnebier GmbH|50.431|7.466
56564|Neuwied|50.433|7.463
56566|Neuwied|50.437|7.545
56567|Neuwied|50.456|7.469
56575|Weißenthurm|50.417|7.451
56578|Berge & Meer Touristik GmbH|50.505|7.487
56579|Hardert|50.517|7.500
56581|Melsbach|50.514|7.467
56584|Rüscheid|50.500|7.567
56587|Oberhonnefeld-Gierend|50.550|7.522
56588|Waldbreitbach|50.550|7.417
56589|Datzeroth|50.524|7.419
56593|Krunkel|50.595|7.516
56594|Willroth|50.569|7.527
56598|Rheinbrohl|50.492|7.342
56599|Leutesdorf|50.450|7.383
56624|Landesversicherungsanstalt Rheinland-Pfalz ZwSt. Andernach|50.436|7.408
56626|Andernach|50.431|7.404
56630|Kretz|50.396|7.362
56637|Plaidt|50.393|7.393
56642|Kruft|50.383|7.333
56645|Nickenich|50.414|7.327
56647|E.ON Real Estate GmbH|50.388|7.404
56648|Saffig|50.383|7.417
56651|Niederdürenbach|50.450|7.192
56653|Wehr|50.433|7.250
56656|Brohl-Lützing|50.483|7.329
56659|Burgbrohl|50.455|7.277
56723|Mahnstelle Amtsgericht Mayen|50.329|7.231
56724|Agentur für Arbeit Mayen|50.327|7.237
56725|Deutsche Post AG Filialbezirksleitung Mayen|50.327|7.225
56727|Reudelsterz|50.328|7.200
56729|Boos|50.333|7.083
56736|Kottenheim|50.350|7.250
56743|Mendig|50.362|7.280
56745|Weibern|50.400|7.150
56746|Hohenleimbach|50.420|7.110
56751|Kollig|50.283|7.283
56753|Mertloch|50.270|7.312
56754|Möntenich|50.218|7.254
56759|Leienkaul|50.233|7.083
56761|Düngenheim|50.233|7.167
56766|Horperath|50.209|6.979
56767|Kaperich|50.250|6.984
56769|Bereborn|50.283|7.000
56812|Valwig|50.145|7.164
56814|Faid|50.147|7.168
56818|Klotten|50.167|7.200
56820|Briedern|50.092|7.200
56821|Ellenz-Poltersdorf|50.100|7.233
56823|Büchel|50.173|7.083
56825|Kliding|50.150|7.067
56826|Lutzerath|50.150|6.983
56828|Alflen|50.177|7.040
56829|Pommern|50.183|7.267
56841|Traben-Trarbach|49.951|7.116
56843|Lötzbeuren|49.950|7.161
56850|Hahn|49.967|7.233
56856|Zell|50.029|7.182
56858|Mittelstrimmig|50.067|7.300
56859|Bullay|50.054|7.130
56861|Reil|50.017|7.117
56862|Pünderich|50.040|7.128
56864|Bad Bertrich|50.067|7.033
56865|Moritzheim|50.039|7.283
56867|Briedel|50.017|7.150
56869|Mastershausen|50.067|7.350
57068|Universität|50.906|8.028
57069|Muscheid (Eisen)|50.874|8.022
57070|Agentur für Arbeit Siegen|50.878|8.028
57072|Siegen|50.873|8.010
57074|Siegen|50.862|8.034
57076|Siegen|50.899|8.031
57078|Siegen|50.912|8.008
57080|Siegen|50.834|8.022
57110|Deutsche Post AG Direkt Marketing Center Siegen|50.912|7.911
57223|Kreuztal|50.968|7.989
57234|Wilnsdorf|50.817|8.100
57250|Netphen|50.900|8.151
57258|Freudenberg|50.897|7.874
57271|Hilchenbach|50.997|8.111
57289|Robert Thomas Metall- u. Elektrowerke GmbH & Co. KG|50.785|8.002
57290|Neunkirchen|50.800|8.000
57299|Burbach|50.751|8.079
57319|Bad Berleburg Stünzel|51.033|8.409
57334|Bad Laasphe|50.941|8.330
57339|Erndtebrück|50.989|8.253
57368|Lennestadt|51.117|8.067
57392|Schmallenberg|51.155|8.285
57399|Kirchhundem|51.086|8.089
57413|Finnentrop|51.168|7.973
57437|Viega GmbH & Co.KG|51.129|7.901
57439|Attendorn|51.126|7.903
57462|Olpe|51.029|7.851
57482|Wenden|50.967|7.867
57489|Drolshagen|51.024|7.774
57517|AOK - Die Gesundheitskasse|50.794|7.850
57518|Alsdorf|50.777|7.872
57520|Grünebach|50.725|7.901
57537|Forst|50.779|7.735
57539|Bitzen|50.770|7.694
57548|Kirchen|50.809|7.886
57555|Mudersbach|50.821|7.938
57562|Herdorf|50.777|7.954
57567|Daaden|50.733|7.967
57572|Harbach|50.850|7.850
57577|Hamm|50.760|7.682
57578|Elkenroth|50.733|7.883
57580|Gebhardshain|50.750|7.817
57581|Katzwinkel|50.815|7.822
57583|Mörlen|50.699|7.880
57584|Wallmenroth|50.794|7.837
57586|Weitefeld|50.725|7.928
57587|Birken-Honigsessen|50.817|7.733
57589|Niederirsen|50.750|7.617
57609|Finanzamt|50.688|7.649
57610|Altenkirchen|50.683|7.658
57612|Helmeroth|50.717|7.658
57614|Oberwambach|50.650|7.650
57626|Sparkasse Westerwald-Sieg|50.662|7.817
57627|Hachenburg|50.691|7.778
57629|Mörsbach|50.683|7.815
57632|Seifen|50.649|7.533
57635|Mehren|50.700|7.517
57636|Mammelzen|50.700|7.675
57638|Obernau|50.667|7.585
57639|Rodenbach|50.632|7.658
57641|Oberlahr|50.623|7.517
57642|Alpenrod|50.633|7.867
57644|Welkenbach|50.650|7.733
57645|Nister|50.676|7.838
57647|Nistertal|50.625|7.892
57648|Unnau|50.658|7.912
58079|AOK NordWest|51.362|7.469
58080|Agentur für Arbeit Hagen|51.351|7.441
58081|Amtsgericht Hagen -Mahnabteilung-|51.385|7.479
58082|Westfalia Werkzeugcompany GmbH & Co.KG|51.381|7.513
58083|Westfalia Technica GmbH|51.382|7.518
58084|FernUniversität in Hagen|51.377|7.491
58085|Funke NRW Redaktionsgesellschaft mbH Westfalenpost|51.360|7.472
58086|Deutsche Telekom AG Niederlassung Hagen|51.363|7.480
58089|Hagen|51.380|7.439
58091|Hagen|51.320|7.508
58093|Hagen|51.366|7.521
58095|Hagen|51.361|7.479
58097|Hagen|51.367|7.478
58099|Hagen|51.399|7.490
58117|VDF Vogtland GmbH|51.356|7.560
58119|Hagen|51.353|7.563
58133|FSR Förderverein zur Schulung von Reiseleitern e.V.|51.345|7.421
58135|Hagen|51.347|7.427
58147|WHG Westdeutsche Handelsgesellschaft mbH|51.402|7.493
58237|Fleischhacker KG Laboreinrichtungen Medizintechnik|51.441|7.563
58239|Schwerte|51.444|7.567
58256|Ennepetal|51.298|7.363
58283|Stadtverwaltung Gevelsberg|51.328|7.351
58285|Gevelsberg|51.320|7.339
58292|C. & W. Sichelschmidt GmbH & Co. KG|51.381|7.362
58298|Amtsgericht und Jugendarrestanstalt|51.388|7.390
58300|Wetter (Ruhr)|51.388|7.393
58311|Sanoreform GmbH|51.423|7.437
58313|Herdecke|51.400|7.436
58330|Amtsgericht Schwelm|51.290|7.298
58332|Schwelm|51.286|7.294
58339|Breckerfeld|51.259|7.468
58448|Private Universität Witten/Herdecke|51.452|7.357
58449|Sparkasse Witten|51.440|7.337
58452|Witten|51.431|7.334
58453|Witten|51.443|7.363
58454|Witten|51.464|7.374
58455|Witten|51.445|7.330
58456|Witten|51.405|7.258
58505|Finanzamt Lüdenscheid|51.223|7.629
58507|Lüdenscheid|51.226|7.634
58509|Lüdenscheid|51.227|7.613
58511|Lüdenscheid|51.217|7.646
58513|Lüdenscheid|51.246|7.620
58515|Lüdenscheid|51.201|7.626
58540|Meinerzhagen|51.107|7.648
58553|Halver|51.186|7.498
58566|Kierspe|51.134|7.591
58579|Schalksmühle|51.241|7.528
58603|Agentur für Arbeit Iserlohn|51.373|7.706
58634|Creditreform Iserlohn Wick KG|51.376|7.701
58636|Iserlohn|51.380|7.703
58638|Iserlohn|51.374|7.696
58640|Iserlohn|51.367|7.700
58642|Iserlohn|51.371|7.611
58644|Iserlohn|51.325|7.697
58675|Hemer|51.387|7.770
58706|Menden|51.441|7.789
58708|Menden|51.455|7.776
58710|Menden|51.419|7.826
58730|Fröndenberg|51.476|7.769
58739|Wickede|51.496|7.866
58762|Altena|51.295|7.673
58769|Nachrodt-Wiblingwerde|51.317|7.617
58791|Werdohl|51.260|7.766
58802|Balve|51.331|7.864
58809|Neuenrade|51.283|7.782
58840|Plettenberg|51.209|7.873
58849|Herscheid|51.192|7.806
59056|Agentur für Arbeit Hamm|51.678|7.820
59057|Commerzbank AG|51.677|7.806
59059|Commerzbank AG|51.677|7.806
59060|Commerzbank AG ComTs West GmbH|51.678|7.815
59061|Agentur für Arbeit Hamm|51.677|7.819
59062|HUK-Coburg|51.679|7.814
59063|Hamm|51.675|7.841
59065|Hamm|51.680|7.813
59067|Hamm|51.674|7.780
59069|Hamm|51.645|7.861
59071|Hamm|51.691|7.870
59073|Hamm|51.683|7.800
59075|Hamm|51.687|7.736
59077|Hamm|51.642|7.734
59089|Standard-Metallwerke GmbH|51.566|8.007
59090|Deutsche Post AG Niederlassung BRIEF Hamm|51.560|7.894
59172|Stadtverwaltung|51.587|7.666
59174|Kamen|51.592|7.664
59192|Bergkamen|51.616|7.644
59199|Bönen|51.600|7.767
59215|LR Health & Beauty Systems GmbH|51.773|7.945
59225|Amtsgericht|51.763|7.895
59227|Ahlen|51.760|7.885
59229|Ahlen|51.750|7.897
59267|Finanzamt Beckum|51.757|8.041
59269|Beckum|51.756|8.041
59299|Hammelmann GmbH|51.828|8.143
59302|Oelde|51.829|8.147
59320|Ennigerloh|51.838|8.031
59329|Wadersloh|51.733|8.250
59348|Lüdinghausen|51.768|7.444
59366|Volksbank Kamen-Werne eG|51.666|7.633
59368|Werne|51.664|7.634
59379|Selm|51.697|7.468
59385|Compass Yachtzubehör Handels-GmbH|51.791|7.609
59387|Ascheberg|51.783|7.617
59394|Nordkirchen|51.738|7.522
59399|Olfen|51.708|7.379
59423|Unna|51.530|7.676
59425|Unna|51.548|7.685
59427|Unna|51.539|7.728
59438|V.W. WERKE WIEDERHOLT|51.506|7.601
59439|Holzwickede|51.500|7.633
59455|Stadtwerke Werl GmbH|51.554|7.915
59457|Werl|51.555|7.914
59469|Ense|51.513|7.949
59490|Agentur für Arbeit Soest|51.573|8.099
59491|CEAG Notlichtsysteme GmbH|51.565|8.102
59494|Soest|51.576|8.106
59495|Kreis Soest|51.573|8.114
59505|Bad Sassendorf|51.583|8.167
59510|Lippetal|51.677|8.122
59514|Welver|51.617|7.967
59519|Möhnesee|51.500|8.133
59552|Hella KG Hueck & Co.|51.672|8.360
59553|Hermann Bach GmbH & Co. KG|51.674|8.350
59555|Lippstadt|51.677|8.341
59556|Lippstadt|51.667|8.350
59557|Lippstadt|51.657|8.344
59558|Lippstadt|51.667|8.350
59578|Westf. Klinik für Psychiatrie und Psychotherapie|51.452|8.355
59581|Warstein|51.466|8.311
59590|Geseke|51.641|8.511
59597|Erwitte|51.603|8.291
59602|Rüthen|51.491|8.436
59609|Anröchte|51.567|8.333
59753|Sparkasse Arnsberg-Sundern|51.434|7.976
59755|Arnsberg|51.383|8.083
59757|Arnsberg|51.383|8.083
59759|Arnsberg|51.426|7.991
59817|Bezirksregierung Arnsberg|51.400|8.074
59818|Landgericht|51.395|8.063
59821|Arnsberg|51.400|8.063
59823|Arnsberg|51.383|8.083
59844|SKS Scheffer-Klute GmbH|51.325|8.005
59846|Sundern|51.328|8.004
59870|Stadtverwaltung|51.348|8.283
59872|Meschede|51.350|8.283
59889|Eslohe|51.267|8.235
59909|Bestwig|51.361|8.401
59929|Brilon|51.395|8.572
59939|Olsberg|51.356|8.489
59955|Winterberg|51.193|8.535
59964|Medebach|51.197|8.706
59969|Bromskirchen|51.102|8.623
60060|PricewaterhouseCoopers AG Wirtschaftsprüfungsgesellschaft|50.112|8.653
60185|Tower 185 Immobilien GmbH & Co. KG|50.112|8.653
60222|Hessischer Rundfunk|50.136|8.675
60223|Gontard & Metallbank AG|50.112|8.660
60252|Zürich Beteiligungs-AG|50.111|8.655
60254|Deutsche Bank AG Filiale|50.112|8.676
60255|Frankfurter Sparkasse|50.107|8.740
60256|Amtsgericht Frankfurt am Main|50.116|8.690
60257|Allianz Versicherungen|50.099|8.667
60259|Agentur für Arbeit Frankfurt am Main|50.111|8.691
60261|Commerzbank AG|50.111|8.683
60262|Deutsche Bank AG|50.114|8.668
60263|Deutsche Bundesbank|50.136|8.650
60264|Deutscher Fachverlag GmbH|50.104|8.646
60265|DZ Bank AG|50.110|8.661
60267|Frankfurter Allgemeine Zeitung GmbH|50.109|8.630
60270|Agentur für Arbeit Frankfurt am Main|50.111|8.691
60274|DZ Bank AG|50.110|8.661
60275|Stadt Frankfurt am Main -Der Magistrat-|50.111|8.683
60276|Stadtwerke Frankfurt am Main GmbH|50.111|8.688
60277|Avaya GmbH & Co. KG|50.116|8.630
60278|Commerzbank AG|50.111|8.683
60279|Commerzbank AG|50.111|8.683
60280|Commerzbank AG|50.111|8.683
60281|Commerzbank AG|50.111|8.683
60282|Commerzbank AG|50.111|8.683
60284|MVB GmbH|50.112|8.677
60285|Deutsche Post Transport GmbH Frankfurt am Main|50.114|8.653
60286|American Express Reisescheck|50.116|8.630
60287|Commerzbank AG|50.111|8.683
60289|Commerzbank AG Cobranding Kreditkartenservice|50.111|8.683
60290|Postbank Frankfurt|50.134|8.573
60291|DAK -Sozialversicherungswahlen-|50.105|8.682
60296|American Express Europe S.A (Germany branch)|50.116|8.630
60297|Landesbank Hessen-Thüringen|50.112|8.672
60298|First Data Deutschland GmbH|50.222|8.621
60300|Stadt Frankfurt am Main -Ordnungsamt-|50.099|8.634
60301|Commerzbank AG Dresdner Corporate Card Service|50.109|8.672
60304|GZS Gesellschaft für Zahlungssysteme mbH|50.222|8.621
60305|Finanzamt Frankfurt am Main I|50.103|8.659
60306|Frankfurt am Main|50.116|8.670
60307|Stadt- und Universitätsbibliothek|50.120|8.655
60308|Frankfurt am Main|50.112|8.653
60309|Volksfürsorge Schadenzentrum|50.129|8.683
60310|Frankfurt am Main|50.111|8.673
60311|Frankfurt am Main|50.111|8.683
60313|Frankfurt am Main|50.115|8.682
60314|Frankfurt am Main|50.114|8.712
60316|Frankfurt am Main|50.121|8.697
60318|Frankfurt am Main|50.125|8.687
60320|Frankfurt am Main|50.139|8.672
60322|Frankfurt am Main|50.125|8.676
60323|Frankfurt am Main|50.122|8.665
60325|Frankfurt am Main|50.115|8.660
60326|Frankfurt am Main|50.102|8.630
60327|Frankfurt am Main|50.104|8.652
60329|Frankfurt am Main|50.107|8.666
60377|Generali Schadenbüro|50.129|8.683
60379|DAK-Gesundheit|50.128|8.768
60380|Bau-Berufsgenossenschaft|50.131|8.711
60382|Allessa GmbH|50.128|8.768
60385|Frankfurt am Main|50.125|8.711
60386|Frankfurt am Main|50.127|8.755
60388|Frankfurt am Main|50.151|8.754
60389|Frankfurt am Main|50.138|8.712
60422|DIFA Deutsche Immobilien Fonds AG|50.117|8.672
60423|Deutsche Gesellschaft für Qualität|50.164|8.653
60424|DER Touristik Frankfurt GmbH & Co.KG|50.168|8.635
60428|Rodenstock GmbH|50.193|8.659
60429|Presse-Vertriebs-Gesellschaft KG|50.190|8.654
60431|Frankfurt am Main|50.146|8.655
60433|Frankfurt am Main|50.160|8.668
60435|Frankfurt am Main|50.154|8.691
60437|Frankfurt am Main|50.192|8.675
60438|Frankfurt am Main|50.179|8.632
60439|Frankfurt am Main|50.160|8.634
60482|R+V Versicherung Frankfurt|50.117|8.630
60484|Wirtschaftsverband der deutschen Kautschukindustrie e. V. (W.d.K.)|50.121|8.645
60485|Deutsche Börse AG|50.136|8.569
60486|Frankfurt am Main|50.116|8.636
60487|Frankfurt am Main|50.126|8.641
60488|Frankfurt am Main|50.142|8.616
60489|Frankfurt am Main|50.125|8.609
60490|THA Immo Verwaltungs GmbH|50.117|8.628
60519|IG Metall Vorstand|50.104|8.666
60521|ADAC Hessen-Thüringen e.V.|50.085|8.629
60523|Nestle Deutschland AG|50.085|8.629
60524|HUK-Coburg Geschäfts- und Schadenaußenstelle|50.085|8.629
60525|Deutscher Olympischer Sportbund|50.082|8.632
60528|Frankfurt am Main|50.084|8.644
60529|Frankfurt am Main|50.084|8.592
60544|Deutsche Post AG NL internationale Produktion BRIEF Frankfurt am Main|50.030|8.568
60546|Lufthansa Group Taste & More GmbH|50.030|8.568
60547|Flughafen Frankfurt Main AG|50.030|8.568
60549|Frankfurt am Main|50.041|8.570
60589|Mc Cann Erickson GmbH|50.099|8.656
60590|Universitätsklinikum Frankfurt|50.096|8.661
60591|Nassauische Heimstätte Wohnungs- und Entwicklungsges. mbH|50.102|8.686
60594|Frankfurt am Main|50.104|8.689
60596|Frankfurt am Main|50.097|8.674
60598|Frankfurt am Main|50.090|8.682
60599|Frankfurt am Main|50.096|8.711
60600|PATRIZIA THE SQUAIRE 18|50.046|8.579
60607|Deutsche Telekom AG Niederlassung 2 Frankfurt am Main|50.142|8.657
60608|1822 direkt Gesellschaft der Frankfurter Sparkasse mbH|50.137|8.743
60609|BHW Bausparkasse AG|50.126|8.586
60610|Deutsche Post AG Niederlassung BRIEF Frankfurt am Main|50.092|8.631
60611|Deutsche Post AG c/o Customer Service Center GmbH Kundenservice int.|50.114|8.653
60612|Deutsche Asset & Wealth Management Investment GmbH|50.109|8.659
60613|Commerzbank AG Dresdner Corporate Card Service|50.109|8.672
60614|Mediapolis Horizons Media GmbH|50.101|8.640
60615|MorgenFund GmbH|50.116|8.635
60620|Hessischer Rundfunk Werbung GmbH|50.136|8.675
60621|Union Investment Service Bank AG|50.109|8.677
60622|UniCredit Bank AG|50.111|8.673
60623|MAINOVA AG|50.119|8.634
60624|Ferrero Management Services & Consulting GmbH & Co. KG|50.096|8.695
60625|DekaBank, Deutsche Girozentrale|50.112|8.667
60626|Commerzbank AG Group Banking Operations Credit|50.111|8.683
60627|Allianz Shared Infrastructure Services GmbH (ASIC)|50.106|8.670
60628|ING-DiBa AG|50.114|8.649
60629|Johann Wolfgang Goethe-Universität|50.123|8.663
60630|Xchanging Transaction Bank GmbH|50.126|8.586
60631|Bundesanstalt für Landwirtschaft und Ernährung|50.133|8.677
60632|FIFA Fußballweltmeisterschaft 2006 Organisationskomitee Deutschland|50.067|8.640
60633|Deutsche Bank AG Geschäfts- und Privatkunden AG Qualitätsmanagement|50.115|8.642
60634|Deutsche Vermögensberatung Aktiengesellschaft|50.104|8.666
60637|Commerzbank AG Group Banking Operations Credit|50.111|8.683
60638|Lufthansa Group Taste & More GmbH|50.030|8.568
60639|Deutsche Bank AG Zahlungsverkehr|50.114|8.668
60640|Europäische Zentralbank|50.110|8.703
60643|DB Fernverkehr AG Bahn Card|50.107|8.640
60644|DB Fernverkehr AG Bahn Card|50.107|8.640
60645|DB Fernverkehr AG Bahn Card|50.107|8.640
60647|Servicecenter Fahrgastrechte|52.516|13.328
60651|Deutsche Post AG, Abt. 1U1|50.716|7.130
60652|Deutsche Post AG, Abt. 1U1|50.716|7.130
60699|Deutsche Post AG GB V B GWK Direkt Marketing Center Frankfurt|50.114|8.653
61116|planet Radio|50.188|8.745
61118|Bad Vilbel|50.179|8.738
61130|Nidderau|50.238|8.867
61137|Schöneck|50.206|8.833
61138|Niederdorfelden|50.194|8.800
61167|Amtsgericht|50.333|8.753
61169|Friedberg|50.337|8.756
61182|ESAB-Hancock GmbH|50.228|8.762
61184|Karben|50.230|8.772
61191|Rosbach vor der Höhe Nieder-Rosbach|50.301|8.694
61194|Niddatal|50.283|8.833
61197|Florstadt|50.329|8.917
61200|Wölfersheim|50.400|8.817
61203|Reichelsheim|50.356|8.874
61206|Wöllstadt|50.283|8.767
61209|Echzell|50.389|8.886
61229|Gesundheitszentrum Wetterau gGmbH Rechnungswesen GZW-West|50.361|8.744
61231|Bad Nauheim|50.365|8.739
61239|Ober-Mörlen|50.373|8.691
61250|Usingen|50.336|8.537
61267|Neu-Anspach|50.317|8.500
61273|Wehrheim|50.300|8.567
61276|Weilrod|50.333|8.417
61279|Grävenwiesbach|50.390|8.457
61300|Bundesverwaltungsamt|50.239|8.588
61341|Start Amadeus GmbH|50.219|8.617
61342|Agentur für Arbeit Bad Homburg|50.213|8.655
61343|DMS Direct-Mail-Service GmbH|50.221|8.618
61344|Meda Pharma GmbH & Co. KG|50.218|8.617
61345|Baloise Sachversicherung AG Deutschland|50.221|8.624
61346|Fresenius Medical Care Nephrologica Deutschland GmbH|50.215|8.623
61348|Bad Homburg vor der Höhe|50.227|8.612
61350|Bad Homburg vor der Höhe|50.238|8.602
61352|Bad Homburg vor der Höhe|50.217|8.617
61378|H.E.A.D. HOTEL EQUIPMENT AND DESIGN GmbH|50.078|8.634
61381|Friedrichsdorf|50.250|8.643
61389|Schmitten|50.267|8.450
61434|DA Deutsche Allgemeine Versicherung AG|50.111|8.655
61435|Alte Leipziger|50.212|8.574
61437|Lafarge Roofing GmbH|50.204|8.581
61440|Oberursel|50.207|8.578
61449|Steinbach (Taunus)|50.165|8.571
61462|Königstein im Taunus|50.180|8.471
61474|Magistrat der Stadt Kronberg|50.178|8.508
61476|Kronberg im Taunus|50.179|8.513
61479|Glashütten|50.217|8.400
63057|Agentur für Arbeit Offenbach|50.107|8.754
63059|AXA / DBV Krankenversicherung AG|50.105|8.742
63060|AOK - Die Gesundheitskasse in Hessen|50.135|8.921
63061|Stadtverwaltung|50.106|8.761
63063|Büro Werner GmbH & Co KG|50.098|8.762
63064|Deutsche Post AG Bewerberservice|50.083|8.745
63065|Offenbach|50.105|8.762
63067|Offenbach|50.107|8.734
63069|Offenbach|50.089|8.749
63071|Offenbach|50.099|8.785
63073|Offenbach|50.100|8.767
63075|Offenbach|50.123|8.792
63106|ESQUIRE-Lederwaren Rupp & Ricker GmbH|50.024|8.899
63110|Rodgau|50.026|8.886
63126|Stadtverwaltung|50.019|8.791
63128|Dietzenbach|50.010|8.778
63147|Herth & Buss|50.053|8.810
63150|Heusenstamm|50.056|8.801
63165|Mühlheim|50.108|8.832
63177|Picard Lederwaren GmbH & Co. KG|50.070|8.854
63179|Obertshausen|50.071|8.851
63222|Brady GmbH|49.987|8.666
63223|SAG GmbH|49.997|8.653
63225|Langen|49.990|8.668
63256|Philipp Holzmann AG|50.053|8.656
63257|MMI-MEDIZINISCHE MEDIEN INFORMATIONS GMBH|50.044|8.688
63258|Lufthansa AirPlus Servicekarten GmbH Servicekarten|50.045|8.686
63259|Mobil Krankenkasse|50.048|8.713
63263|Neu-Isenburg|50.058|8.692
63299|Stadtverwaltung|50.029|8.696
63303|Dreieich|50.020|8.696
63317|The Bradford Exchange, Ltd.|49.964|8.823
63318|Der Magistrat der Stadt Rödermark|49.978|8.828
63322|Rödermark|49.974|8.828
63328|SMC Deutschland GmbH|49.965|8.660
63329|Egelsbach|49.968|8.663
63405|Hanau|50.133|8.917
63438|Deutsche Bank Privat- und Geschäftskunden Service AG|50.115|8.642
63441|Deutsche Bank AG|50.115|8.642
63442|Agentur für Arbeit Hanau|50.122|8.931
63443|sheego GmbH|50.123|8.920
63446|Stadtverwaltung|50.133|8.920
63447|Flexa GmbH & Co. KG|50.096|8.900
63450|Hanau|50.132|8.921
63452|Hanau|50.144|8.917
63454|Hanau|50.139|8.886
63456|Hanau|50.114|8.911
63457|Hanau|50.106|8.950
63475|SSL Healthcare Deutschland GmbH|50.134|8.831
63477|Maintal|50.150|8.833
63486|Bruchköbel|50.178|8.923
63499|Schneider Electric GmbH|50.045|8.970
63500|Seligenstadt|50.043|8.974
63505|Langenselbold|50.177|9.040
63512|Hainburg|50.083|8.933
63517|Rodenbach|50.150|9.033
63526|Erlensee|50.163|8.978
63532|anwr Ariston-Nord-West-Ring eG|50.016|9.002
63533|Mainhausen|50.013|8.990
63538|Großkrotzenburg|50.083|8.983
63543|Neuberg|50.200|8.983
63546|Hammersbach|50.217|8.983
63549|Ronneburg|50.228|9.056
63569|Kreisausschuß des Main-Kinzig-Kreises Amt 65 Zentrale Dienste|50.202|9.186
63571|Gelnhausen|50.202|9.187
63579|Freigericht|50.132|9.135
63584|Gründau|50.206|9.139
63589|Linsengericht|50.167|9.217
63594|Hasselroth|50.167|9.100
63599|Biebergemünd|50.181|9.286
63607|Wächtersbach|50.255|9.296
63619|Bad Orb|50.228|9.348
63628|Bad Soden-Salmünster|50.276|9.367
63633|Birstein|50.350|9.300
63636|Brachttal|50.317|9.283
63637|Jossgrund|50.179|9.458
63639|Flörsbachtal|50.121|9.438
63652|Büdingen Dent|50.289|9.113
63654|Büdingen|50.290|9.111
63667|Nidda|50.413|9.006
63674|Altenstadt|50.288|8.944
63679|Schotten|50.504|9.125
63683|Ortenberg|50.356|9.056
63688|Gedern|50.425|9.198
63691|Ranstadt|50.357|8.984
63694|Limeshain|50.259|8.978
63695|Glauburg|50.317|9.000
63697|Hirzenhain|50.400|9.133
63699|Kefenrod|50.345|9.211
63715|Agentur für Arbeit Aschaffenburg|49.979|9.158
63735|HMK GmbH|49.981|9.276
63736|Sparkasse Aschaffenburg-Alzenau|49.979|9.152
63739|Aschaffenburg|49.976|9.148
63741|Aschaffenburg|49.975|9.131
63743|Aschaffenburg|49.965|9.165
63754|Wellpappe Alzenau|50.092|9.049
63755|Alzenau in Unterfranken|50.089|9.065
63762|Großostheim|49.920|9.076
63768|Hösbach|50.007|9.208
63773|Goldbach|49.999|9.184
63776|Mömbris|50.069|9.164
63784|Mainsite GmbH & Co. KG|49.829|9.154
63785|Obernburg am Main|49.836|9.131
63791|Karlstein am Main|50.049|9.029
63796|Kahl am Main|50.070|9.005
63801|Kleinostheim|50.000|9.067
63806|Adler Modemärkte GmbH|49.964|9.190
63808|Haibach|49.964|9.207
63811|Stockstadt am Main|49.970|9.072
63814|Mainaschaff|49.982|9.090
63820|Elsenfeld|49.843|9.164
63825|Blankenbach|50.078|9.248
63826|Geiselbach|50.123|9.197
63828|Kleinkahl|50.117|9.267
63829|Krombach|50.083|9.206
63831|Wiesen|50.117|9.367
63834|Sulzbach am Main|49.911|9.153
63839|Kleinwallstadt|49.875|9.169
63840|Hausen|49.870|9.210
63843|Niedernberg|49.912|9.137
63846|Laufach|50.017|9.300
63849|Leidersbach|49.901|9.222
63853|Mömlingen|49.860|9.083
63856|Bessenbach|49.969|9.269
63857|Waldaschaff|49.975|9.302
63860|Rothenbuch|49.965|9.394
63863|Eschau|49.819|9.259
63864|Glattbach|50.000|9.150
63867|Johannesberg|50.032|9.143
63868|Großwallstadt|49.879|9.153
63869|Heigenbrücken|50.028|9.371
63871|Heinrichsthal|50.071|9.343
63872|Heimbuchenthal|49.889|9.296
63874|Dammbach|49.858|9.328
63875|Mespelbrunn|49.914|9.292
63877|Sailauf|50.025|9.259
63879|Weibersbrunn|49.931|9.366
63897|Miltenberg|49.705|9.267
63906|Erlenbach am Main|49.803|9.163
63911|Klingenberg am Main|49.785|9.180
63916|Amorbach|49.644|9.222
63920|Großheubach|49.728|9.223
63924|Kleinheubach|49.716|9.196
63925|Laudenbach|49.746|9.176
63927|Bürgstadt|49.715|9.269
63928|Eichenbühl|49.706|9.329
63930|Neunkirchen|49.707|9.402
63931|Kirchzell|49.618|9.178
63933|Mönchberg|49.793|9.269
63934|Röllbach|49.773|9.246
63936|Schneeberg|49.640|9.251
63937|Weilbach|49.668|9.216
63939|Wörth am Main|49.797|9.154
64271|Merck KGaA|49.898|8.654
64272|Agentur für Arbeit Darmstadt|49.863|8.640
64273|Carl Schenck AG|49.879|8.640
64275|Röhm GmbH Chemische Fabrik|49.879|8.636
64276|Deutsche Post AG IT Services GmbH|49.868|8.632
64277|Technische Universität Darmstadt Der Präsident|49.875|8.656
64278|Postbank NL Ffm Außenstelle Darmstadt|49.873|8.650
64279|Merck Accounting Solutions & Services Europe GmbH|49.891|8.611
64280|Goldwell Vertriebs-GmbH|49.816|8.632
64283|Darmstadt|49.872|8.648
64285|Darmstadt|49.859|8.649
64287|Darmstadt|49.868|8.664
64289|Darmstadt|49.897|8.681
64291|Darmstadt|49.911|8.657
64293|Darmstadt|49.888|8.645
64295|Darmstadt|49.861|8.637
64297|Darmstadt|49.819|8.645
64304|Agentur für Arbeit Darmstadt|49.863|8.640
64305|Deutsche Post AG Niederlassung BRIEF Darmstadt|49.859|8.622
64306|Transgourmet Deutschland GmbH & Co. OHG|49.855|8.487
64307|Active Billing GmbH & Co. KG|49.869|8.629
64308|KAO Germany GmbH|49.816|8.632
64319|Pfungstadt|49.806|8.603
64331|Weiterstadt|49.904|8.589
64342|Seeheim-Jugenheim|49.765|8.652
64346|Intermail Direktmarketing GmbH|49.861|8.590
64347|Griesheim|49.861|8.572
64354|Reinheim|49.829|8.836
64367|Mühltal|49.816|8.708
64372|Ober-Ramstadt|49.831|8.749
64380|Roßdorf|49.860|8.762
64385|Reichelsheim|49.712|8.839
64390|Erzhausen|49.955|8.648
64395|Brensbach|49.774|8.884
64397|Modautal|49.761|8.721
64401|Groß-Bieberau|49.801|8.824
64404|Bickenbach|49.759|8.617
64405|Fischbachtal|49.765|8.785
64407|Fränkisch-Crumbach|49.746|8.859
64409|Messel|49.938|8.741
64517|Cover Girl GmbH|49.930|8.497
64518|Fagro Press- und Stanzwerk GmbH|49.913|8.483
64520|AOK Die Gesundheitskasse in Hessen|49.913|8.486
64521|Groß-Gerau|49.921|8.482
64542|das inserat Verlag GmbH|49.982|8.582
64543|Der Magistrat der Stadt Mörfelden-Walldorf|49.979|8.574
64545|Gesipa Blindniettechnik GmbH|50.015|8.581
64546|Mörfelden-Walldorf|49.995|8.584
64560|Riedstadt|49.834|8.496
64569|Nauheim|49.951|8.463
64572|Büttelborn|49.903|8.523
64579|Gernsheim|49.753|8.489
64584|Biebesheim am Rhein|49.784|8.474
64589|Stockstadt am Rhein|49.809|8.473
64623|AOK - Die Gesundheitskasse in Hessen|49.677|8.618
64624|Sirona International Holding GmbH|49.669|8.618
64625|Bensheim|49.684|8.618
64646|Heppenheim (Bergstraße)|49.641|8.637
64653|Lorsch|49.650|8.567
64658|Fürth|49.651|8.785
64665|Alsbach-Hähnlein|49.739|8.596
64668|Rimbach|49.625|8.763
64673|Zwingenberg|49.724|8.611
64678|Lindenfels|49.684|8.781
64683|Einhausen|49.677|8.548
64686|Lautertal|49.726|8.703
64689|Grasellenbach|49.630|8.882
64711|Erbach|49.661|8.994
64720|Michelstadt|49.676|9.004
64732|Bad König|49.743|9.008
64738|Gemeindeverwaltung|49.801|9.004
64739|Höchst im Odenwald|49.800|8.999
64743|Beerfelden|49.569|8.974
64747|Breuberg|49.800|9.067
64750|Lützelbach|49.788|9.075
64753|Brombachtal|49.733|8.962
64754|Hesseneck|49.570|9.063
64756|Mossautal|49.653|8.929
64757|Rothenberg|49.499|8.919
64807|Dieburg|49.897|8.846
64823|Groß-Umstadt|49.869|8.932
64832|Babenhausen|49.965|8.951
64839|Münster|49.923|8.868
64846|Groß-Zimmern|49.876|8.834
64850|Schaafheim|49.924|9.009
64853|Otzberg|49.826|8.922
64859|Eppertshausen|49.951|8.854
65164|AXA Versicherung AG (Colonia)|50.965|7.053
65166|Agentur für Arbeit Wiesbaden|50.081|8.219
65169|DBV-Winterthur Lebensversicherung AG|50.074|8.255
65170|DBV-Winterthur Lebensversicherung Aktiengesellschaft|50.063|8.272
65171|DBV Deutsche Beamten-Versicherung AG|50.074|8.255
65172|DBV-Winterthur Krankenversicherung AG|50.074|8.255
65173|RHI Magnesita Deutschland AG|50.073|8.244
65174|InfraServ GmbH & Co.|50.072|8.243
65175|Universum Verlag GmbH|50.077|8.242
65176|ITT Rheinhütte Pumpen GmbH|50.043|8.216
65177|Dow Silicones Deutschland GmbH|50.047|8.205
65178|DBV-Winterthur Holding Aktiengesellschaft|50.063|8.272
65179|Zusatzversorgungskasse des Baugewerbes|50.070|8.253
65180|Statistisches Bundesamt|50.071|8.252
65181|R+V Versicherung|50.086|8.244
65182|HUK-Coburg|50.068|8.250
65183|Wiesbaden|50.082|8.239
65185|Wiesbaden|50.077|8.242
65187|Wiesbaden|50.069|8.225
65189|Wiesbaden|50.071|8.257
65191|Wiesbaden|50.088|8.280
65193|Wiesbaden|50.090|8.243
65195|Wiesbaden|50.109|8.197
65197|Wiesbaden|50.079|8.216
65199|Wiesbaden|50.073|8.196
65201|Wiesbaden|50.044|8.204
65203|Wiesbaden|50.045|8.245
65205|Wiesbaden|50.061|8.344
65207|Wiesbaden|50.123|8.302
65209|VR Smart Finanz AG|50.146|8.558
65212|Deutsche Post AG Niederlassung BRIEF Wiesbaden|50.029|8.275
65215|R+V Betriebskrankenkasse|50.056|8.290
65216|PS-Team|50.044|8.162
65218|MCE Bank GmbH|50.007|8.414
65219|Taunusstein|50.150|8.150
65220|Taunusstein|50.150|8.150
65221|Taunusstein|50.150|8.150
65222|Taunusstein|50.150|8.150
65223|Taunusstein|50.150|8.150
65224|Taunusstein|50.150|8.150
65232|Taunusstein|50.138|8.134
65239|Hochheim am Main|50.014|8.352
65307|Bad Schwalbach|50.142|8.070
65321|Heidenrod|50.165|7.954
65326|Aarbergen|50.250|8.067
65329|Hohenstein|50.200|8.067
65341|Vertriebsunion Meynen GmbH & Co. KG|50.046|8.125
65343|Eltville am Rhein|50.033|8.117
65344|Eltville am Rhein|50.033|8.117
65345|Eltville am Rhein|50.033|8.117
65346|Eltville am Rhein|50.033|8.117
65347|Eltville am Rhein|50.013|8.062
65366|Geisenheim|49.985|7.968
65375|Oestrich-Winkel|50.000|8.000
65385|Rüdesheim am Rhein|49.982|7.930
65388|Schlangenbad|50.093|8.103
65391|Lorch|50.066|7.813
65396|Walluf|50.040|8.155
65399|Kiedrich|50.040|8.085
65423|Opel Automobile GmbH|49.992|8.413
65424|Stadtkrankenhaus|49.992|8.420
65428|Rüsselsheim|49.990|8.422
65438|Deutsche Shell|50.006|8.418
65439|Flörsheim|50.013|8.428
65450|SCHENKER-BTL (Deutschland) AG|50.051|8.542
65451|Kelsterbach|50.061|8.529
65462|Ginsheim-Gustavsburg|49.971|8.345
65468|Trebur|49.926|8.407
65473|büroshop24 GmbH|49.987|8.359
65474|Bischofsheim|49.994|8.367
65479|Raunheim|50.013|8.453
65509|Stanley Black & Decker Deutschland GmbH|50.210|8.257
65510|Hünstetten|50.225|8.225
65520|Bad Camberg|50.297|8.269
65527|Niedernhausen|50.163|8.313
65529|Waldems|50.250|8.333
65546|Agentur für Arbeit Limburg an der Lahn|50.390|8.053
65547|Stadtverwaltung Limburg|50.387|8.063
65549|Limburg an der Lahn|50.383|8.061
65550|Limburg an der Lahn|50.383|8.050
65551|Limburg an der Lahn|50.383|8.050
65552|Limburg an der Lahn|50.383|8.050
65553|Limburg an der Lahn|50.383|8.050
65554|Limburg an der Lahn|50.383|8.050
65555|Limburg an der Lahn|50.383|8.050
65556|Limburg an der Lahn|50.383|8.050
65558|Gückingen|50.352|7.997
65580|Verbandsgemeindeverwaltung Diez|50.371|8.017
65582|Aull|50.386|8.002
65589|Hadamar|50.446|8.043
65594|Runkel|50.406|8.155
65597|Hünfelden|50.329|8.148
65599|Dornburg|50.517|8.017
65604|Elz|50.417|8.033
65606|Villmar|50.393|8.193
65611|Brechen|50.356|8.178
65614|Beselich|50.458|8.146
65617|Wachtturm Bibel- und Traktat- Gesellschaft e.V.|50.336|8.244
65618|Selters (Taunus)|50.350|8.267
65620|Waldbrunn (Westerwald)|50.517|8.117
65623|Mudershausen|50.292|8.061
65624|Altendiez|50.367|7.983
65626|Birlenbach|50.358|8.003
65627|Elbtal|50.500|8.050
65629|Niederneisen|50.333|8.050
65717|Innungskrankenkasse|50.085|8.446
65719|Hofheim am Taunus|50.090|8.449
65754|Bundesamt für Wirtschaft und Ausfuhrkontrolle (BAFA)|50.135|8.570
65755|Deutsche Bank AG|50.134|8.573
65756|Avoxa - Mediengruppe Deutsche Apotheker GmbH, Apothekerhaus Eschborn|50.135|8.572
65757|Samsung C&T Deutschland GmbH|50.160|8.535
65758|Eurohypo Aktiengesellschaft|50.138|8.582
65760|Eschborn|50.143|8.571
65779|Kelkheim (Taunus)|50.137|8.450
65784|TASSO|50.071|8.491
65795|Hattersheim|50.078|8.476
65810|Barmer Ersatzkasse|50.148|8.500
65812|Bad Soden am Taunus|50.141|8.505
65817|Eppstein|50.143|8.392
65823|Procter & Gamble GmbH|50.144|8.531
65824|Schwalbach am Taunus|50.150|8.533
65830|Kriftel|50.084|8.470
65835|Liederbach am Taunus|50.118|8.489
65840|Clariant GmbH|50.129|8.521
65842|Uelzener Maschinenfabrik Friedrich Maurer GmbH|50.131|8.518
65843|Sulzbach|50.134|8.528
65844|Ticona GmbH|50.129|8.521
65925|Süwag Energie AG|50.108|8.546
65927|Sanofi-Aventis Deutschland GmbH|50.096|8.538
65929|Frankfurt am Main|50.105|8.539
65931|Frankfurt am Main|50.091|8.504
65933|Frankfurt am Main|50.098|8.600
65934|Frankfurt am Main|50.103|8.575
65936|Frankfurt am Main|50.121|8.566
66087|Union Reiseversicherung AG ( URV )|49.232|7.031
66088|Agentur für Arbeit Saarbrücken|49.239|6.986
66090|Mercedes-Benz Banking Service GmbH|49.227|7.025
66094|MediServ GmbH|49.225|7.042
66097|Deutsche Post AG Direkt Marketing Center Saarbrücken|49.240|6.956
66098|Innungskrankenkasse Südwest|49.236|6.992
66099|UKV ( Union Krankenversicherung AG)|49.232|7.031
66100|Saarländischer Rundfunk Funkhaus Halberg|49.221|7.035
66101|Cosmos Direkt Versicherung|49.232|7.007
66102|Staatl. Lotterie Ein. M. Weber KG|49.240|6.980
66103|Saarbrücker Media Verkaufsgesellschaft|49.235|6.990
66104|IHK Saarland|49.237|6.995
66106|reha GmbH|49.240|6.999
66108|Deutsche Rentenversicherung Saarland|49.241|7.006
66109|HUK Coburg|49.233|7.002
66111|Saarbrücken|49.246|7.002
66113|Saarbrücken|49.243|6.976
66115|Saarbrücken|49.240|6.970
66117|Saarbrücken|49.215|6.968
66119|Saarbrücken|49.209|7.020
66121|Saarbrücken|49.229|7.012
66123|Saarbrücken|49.233|7.000
66125|Saarbrücken|49.272|7.032
66126|Saarbrücken|49.233|7.000
66127|Saarbrücken|49.233|7.000
66128|Saarbrücken|49.233|7.000
66129|Saarbrücken|49.233|7.000
66130|Saarbrücken|49.247|6.910
66131|Saarbrücken|49.233|7.000
66132|Saarbrücken|49.233|7.000
66133|Saarbrücken|49.233|7.000
66150|Deutsche Post AG Niederlassung BRIEF Saarbrücken|49.214|6.968
66265|Heusweiler|49.336|6.930
66271|Kleinblittersdorf|49.158|7.037
66280|Sulzbach/Saar|49.300|7.067
66287|Quierschied|49.317|7.050
66292|Riegelsberg|49.300|6.933
66299|Friedrichsthal|49.328|7.096
66330|Saarstahl AG|49.252|6.851
66333|Völklingen|49.252|6.859
66346|Püttlingen|49.285|6.887
66352|Großrosseln|49.203|6.841
66359|Bous|49.277|6.801
66386|Sankt Ingbert|49.277|7.117
66399|Mandelbachtal|49.183|7.167
66421|Universitätskliniken des Saarlandes|49.315|7.343
66424|Homburg|49.326|7.339
66440|Blieskastel|49.237|7.256
66450|Bexbach|49.346|7.255
66453|Gersheim|49.150|7.200
66458|Praktiker|49.287|7.216
66459|Kirkel|49.283|7.233
66482|Zweibrücken|49.247|7.370
66484|Großsteinhausen|49.200|7.464
66497|Contwig|49.250|7.433
66500|Mauschbach|49.186|7.384
66501|Kleinbundenbach|49.308|7.425
66503|Dellfeld|49.234|7.474
66504|Bottenbach|49.183|7.500
66506|Maßweiler|49.267|7.533
66507|Reifenberg|49.283|7.510
66509|Rieschweiler-Mühlbach|49.233|7.500
66538|Neunkirchen/Saar|49.345|7.180
66539|Neunkirchen/Saar|49.337|7.219
66540|Neunkirchen/Saar|49.367|7.184
66557|Illingen|49.374|7.048
66564|Ottweiler|49.401|7.164
66571|Eppelborn|49.400|6.967
66578|Schiffweiler|49.367|7.133
66583|Spiesen-Elversberg|49.317|7.133
66589|Merchweiler|49.350|7.050
66606|Sankt Wendel|49.466|7.168
66620|Nonnweiler|49.608|6.970
66625|Nohfelden|49.576|7.081
66629|Freisen|49.550|7.250
66636|Tholey|49.484|7.037
66640|Namborn|49.522|7.141
66646|Marpingen|49.452|7.058
66649|Oberthal|49.513|7.084
66661|Assist Heimpflege-Bedarf GmbH|49.465|6.615
66663|Merzig|49.443|6.639
66679|Losheim am See|49.518|6.735
66687|Wadern|49.541|6.888
66693|Mettlach|49.494|6.597
66701|Beckingen|49.400|6.700
66706|Perl|49.472|6.381
66709|Weiskirchen|49.550|6.817
66738|Bundeszentralamt für Steuern Dienstsitz Saarlouis|49.326|6.748
66740|Saarlouis|49.314|6.752
66763|Dillingen|49.356|6.728
66773|Schwalbach|49.300|6.817
66780|Rehlingen-Siersburg|49.376|6.684
66787|Wadgassen|49.267|6.783
66793|Saarwellingen|49.354|6.805
66798|Wallerfangen|49.328|6.711
66802|Überherrn|49.242|6.698
66806|Ensdorf|49.300|6.783
66809|Nalbach|49.383|6.783
66822|Lebach|49.411|6.910
66839|Schmelz|49.433|6.850
66849|Landstuhl|49.413|7.570
66851|Mittelbrunn|49.367|7.625
66862|Kindsbach|49.417|7.617
66869|Schellweiler|49.544|7.396
66871|Ehweiler|49.527|7.352
66877|Ramstein-Miesenbach|49.444|7.555
66879|Niederstaufenbach|49.500|7.527
66882|Hütschenhausen|49.417|7.483
66885|Altenglan|49.559|7.462
66887|Föckelberg|49.583|7.483
66892|Bruchmühlbach-Miesau|49.383|7.433
66894|Bechhofen|49.350|7.450
66901|Schönenberg-Kübelberg|49.407|7.372
66903|Ohmbach|49.443|7.336
66904|Brücken|49.433|7.380
66907|Rehweiler|49.479|7.442
66909|Henschtal|49.479|7.383
66914|Waldmohr|49.383|7.333
66916|Breitenbach|49.425|7.286
66917|Wallhalben|49.317|7.500
66919|Weselberg|49.317|7.583
66950|Finanzamt Pirmasens|49.194|7.608
66951|Stadtverwaltung|49.204|7.596
66953|Pirmasens|49.215|7.629
66954|Pirmasens|49.207|7.591
66955|Pirmasens|49.184|7.613
66957|Trulben|49.145|7.548
66969|Lemberg|49.173|7.651
66976|Rodalben|49.239|7.640
66978|Merzalben|49.263|7.704
66981|Münchweiler an der Rodalb|49.217|7.700
66986|Reno Versandhandel GmbH|49.261|7.562
66987|Thaleischweiler-Fröschen|49.267|7.583
66989|Höhfröschen|49.233|7.567
66994|Dahn|49.151|7.778
66996|Schindhard|49.085|7.749
66999|Hinterweidenthal|49.200|7.750
67055|Agentur für Arbeit Ludwigshafen am Rhein|49.480|8.444
67056|BASF SE|49.495|8.434
67057|Postbank Niederlassung Ludwigshafen|49.474|8.425
67059|Ludwigshafen am Rhein|49.483|8.438
67061|Ludwigshafen am Rhein|49.471|8.445
67063|Ludwigshafen am Rhein|49.499|8.411
67065|Ludwigshafen am Rhein|49.460|8.416
67067|Ludwigshafen am Rhein|49.481|8.435
67069|Ludwigshafen am Rhein|49.523|8.402
67071|Ludwigshafen am Rhein|49.489|8.379
67075|Joseph Vögele AG|49.444|8.403
67076|Deutsche Postbank AG Niederlassung Ludwigshafen|49.474|8.425
67077|Deutsche Post AG Niederlassung BRIEF Ludwigshafen|49.475|8.427
67078|Deutsche Post AG NL Brief Mainz Personaladministration Filial GmbH|49.475|8.427
67082|pronova BKK|49.476|8.456
67098|Bad Dürkheim|49.456|8.081
67105|Schifferstadt|49.384|8.377
67112|Mutterstadt|49.441|8.356
67117|Limburgerhof|49.424|8.392
67122|Altrip|49.436|8.495
67125|Dannstadt-Schauernheim|49.440|8.309
67126|Hochdorf-Assenheim|49.419|8.282
67127|Rödersheim-Gronau|49.430|8.261
67133|Maxdorf|49.488|8.292
67134|Birkenheide|49.481|8.262
67136|Fußgönheim|49.461|8.292
67141|Neuhofen|49.428|8.425
67146|Deidesheim|49.408|8.184
67147|Forst an der Weinstraße|49.426|8.191
67149|Meckenheim|49.404|8.239
67150|Niederkirchen bei Deidesheim|49.415|8.210
67152|Ruppertsberg|49.400|8.196
67157|Wachenheim an der Weinstraße|49.448|8.171
67158|Ellerstadt|49.462|8.259
67159|Friedelsheim|49.447|8.223
67161|Gönnheim|49.448|8.239
67165|Waldsee|49.395|8.440
67166|Otterstadt|49.372|8.448
67167|Erpolzheim|49.489|8.225
67169|Kallstadt|49.491|8.176
67225|Landgericht|49.535|8.351
67227|Frankenthal (Pfalz)|49.539|8.354
67229|Großkarlbach|49.548|8.235
67240|Bobenheim-Roxheim|49.587|8.358
67245|Lambsheim|49.514|8.288
67246|Dirmstein|49.563|8.245
67251|Freinsheim|49.507|8.212
67256|Weisenheim am Sand|49.518|8.248
67258|Heßheim|49.546|8.308
67259|Kleinniedesheim|49.569|8.316
67269|Grünstadt|49.563|8.163
67271|Neuleiningen|49.555|8.144
67273|Dackenheim|49.517|8.167
67278|Bockenheim|49.607|8.185
67280|Ebertsheim|49.576|8.117
67281|Kirchheim an der Weinstraße|49.537|8.192
67283|Obrigheim|49.544|8.204
67292|Kirchheimbolanden|49.663|8.015
67294|Morschheim|49.690|8.046
67295|Bolanden|49.639|8.012
67297|Marnheim|49.633|8.040
67304|Kerzenheim|49.569|8.043
67305|Ramsen|49.537|8.013
67307|Göllheim|49.595|8.051
67308|Biedesheim|49.636|8.109
67310|Hettenleidelheim|49.536|8.074
67311|Tiefenthal|49.539|8.104
67316|Carlsberg|49.504|8.042
67317|Altleiningen|49.508|8.073
67319|Wattenheim|49.522|8.062
67340|Deutsche Rentenversicherung Rheinland-Pfalz|49.320|8.421
67342|Deutsche Rentenversicherung Rheinland-Pfalz|49.320|8.421
67343|Von der Heydt Fachgeschäft für Glas, Porzellan, Hausrat|49.318|8.434
67346|Speyer|49.321|8.431
67354|Römerberg|49.295|8.407
67360|Lingenfeld|49.254|8.339
67361|Freisbach|49.272|8.272
67363|Lustadt|49.245|8.274
67365|Schwegenheim|49.270|8.329
67366|Weingarten|49.260|8.286
67368|Westheim|49.246|8.324
67373|Dudenhofen|49.319|8.389
67374|Hanhofen|49.317|8.341
67376|Harthausen|49.294|8.345
67377|Gommersheim|49.291|8.266
67378|Zeiskam|49.233|8.247
67429|Finanzamt Neustadt|49.354|8.144
67433|Neustadt an der Weinstraße|49.346|8.149
67434|Neustadt an der Weinstraße|49.350|8.136
67435|Neustadt an der Weinstraße|49.357|8.138
67454|Haßloch|49.363|8.258
67459|Böhl-Iggelheim|49.381|8.304
67466|Lambrecht|49.370|8.073
67468|Frankenstein|49.389|8.046
67471|Elmstein|49.367|7.933
67472|Esthal|49.383|7.983
67473|Lindenberg|49.380|8.099
67475|Weidenthal|49.417|8.000
67480|Edenkoben|49.284|8.127
67482|Böbingen|49.283|8.220
67483|Kleinfischlingen|49.263|8.176
67487|Sankt Martin|49.303|8.119
67489|Kirrweiler (Pfalz)|49.302|8.166
67545|RENOLIT SE|49.634|8.355
67547|Worms|49.633|8.362
67549|Worms|49.636|8.334
67550|Worms|49.636|8.360
67551|Worms|49.616|8.275
67574|Osthofen|49.704|8.324
67575|Eich|49.750|8.399
67577|Alsheim|49.768|8.340
67578|Gimbsheim|49.778|8.375
67580|Hamm|49.732|8.433
67582|Mettenheim|49.740|8.326
67583|Guntersblum|49.797|8.346
67585|Dorn-Dürkheim|49.769|8.270
67586|Hillesheim|49.776|8.256
67587|Wintersheim|49.779|8.280
67590|Monsheim|49.637|8.212
67591|Offstein|49.619|8.228
67592|Flörsheim-Dalsheim|49.675|8.209
67593|Westhofen|49.693|8.236
67595|Bechtheim|49.728|8.292
67596|Frettenheim|49.752|8.241
67598|Gundersheim|49.696|8.203
67599|Gundheim|49.676|8.238
67650|Agentur für Arbeit Kaiserslautern|49.439|7.774
67653|Kaiserslautern|49.442|7.770
67655|Kaiserslautern|49.443|7.766
67657|Kaiserslautern|49.450|7.795
67659|Kaiserslautern|49.447|7.761
67661|Kaiserslautern|49.413|7.711
67663|Kaiserslautern|49.436|7.750
67677|Enkenbach-Alsenborn|49.483|7.900
67678|Mehlingen|49.491|7.855
67680|Neuhemsbach|49.517|7.917
67681|Sembach|49.520|7.860
67685|Erzenhausen|49.498|7.625
67686|Mackenbach|49.467|7.583
67688|Rodenbach|49.473|7.658
67691|Hochspeyer|49.442|7.895
67693|Waldleiningen|49.425|7.900
67697|Otterberg|49.503|7.770
67699|Heiligenmoschel|49.544|7.756
67700|Niederkirchen|49.583|7.700
67701|Schallodenbach|49.550|7.717
67705|Stelzenberg|49.368|7.756
67706|Krickenbach|49.367|7.667
67707|Schopp|49.350|7.683
67714|Waldfischbach-Burgalben|49.283|7.667
67715|Geiselberg|49.326|7.697
67716|Heltersberg|49.317|7.717
67718|Schmalenberg|49.333|7.733
67722|Winnweiler|49.567|7.846
67724|Höringen|49.570|7.790
67725|Börrstadt|49.572|7.955
67727|Lohnsfeld|49.550|7.850
67728|Münchweiler an der Alsenz|49.550|7.883
67729|Sippersfeld|49.550|7.933
67731|Otterbach|49.486|7.734
67732|Hirschhorn|49.520|7.679
67734|Katzweiler|49.508|7.683
67735|Mehlbach|49.517|7.717
67737|Frankelbach|49.536|7.646
67742|Lauterecken|49.650|7.580
67744|Löllbach|49.650|7.583
67745|Grumbach|49.650|7.567
67746|Merzweiler|49.667|7.517
67748|Odenbach|49.683|7.650
67749|Nerzweiler|49.609|7.551
67752|Oberweiler-Tiefenbach|49.584|7.617
67753|Hefersweiler|49.600|7.633
67754|Eßweiler|49.558|7.564
67756|Relsberg|49.583|7.550
67757|Kreimbach-Kaulbach|49.550|7.633
67759|Nußbach|49.617|7.717
67806|Bisterschied|49.633|7.792
67808|Weitersweiler|49.633|7.867
67811|Dielkirchen|49.667|7.817
67813|Sankt Alban|49.675|7.867
67814|Dannenfels|49.623|7.947
67816|Standenbühl|49.602|7.997
67817|Imsbach|49.583|7.883
67819|Kriegsfeld|49.710|7.917
67821|Oberndorf|49.717|7.817
67822|Niedermoschel|49.725|7.850
67823|Lettweiler|49.717|7.767
67824|Feilbingert|49.767|7.800
67826|Hallgarten|49.759|7.789
67827|Becherbach|49.650|7.683
67829|Schmittweiler|49.683|7.700
68051|EOS KSI Inkasso Deutschland GmbH|49.453|8.519
68112|Commerzbank AG Mannheim|49.487|8.469
68122|HUK-Coburg|49.480|8.473
68123|Deutsche Telekom AG Niederlassung Mannheim|49.449|8.505
68124|Stadtverwaltung, Verkehrsüberwachung u. Ordnungswidrigkeiten|49.494|8.457
68126|Imtech Deutschland GmbH Co. KG|49.481|8.483
68127|Mannheimer Versicherung|49.478|8.491
68128|ALSTOM Power Generation Aktiengesellschaft|49.506|8.507
68130|Deutsche Post AG Direkt Marketing Center|49.504|8.473
68131|Universität|49.482|8.467
68132|Bauhaus|49.497|8.498
68133|Stadt Mannheim -Technischer Bereich-|49.476|8.471
68134|Victoria Versicherung AG|49.478|8.468
68135|Klinikum Mannheim Gmbh|49.491|8.487
68136|Berufsgenossenschaft Nahrungsmittel und Gastgewerbe|49.474|8.493
68138|Deutsche Post AG Niederlassung BRIEF Mannheim|49.512|8.499
68139|AOK - Die Gesundheitskasse Rhein-Neckar-Odenwald|49.489|8.491
68140|Deutsche Post AG Collection Abt. 8145 B|49.495|8.476
68141|Roland Rechtsschutz Versicherung|49.478|8.476
68142|MVV AG|49.485|8.481
68143|Berrang SE|49.454|8.513
68144|Technischer Überwachungsverein Baden-Württemberg|49.481|8.495
68145|Berufsgenossenschaft Handel und Warenlogistik (BGHW)|49.503|8.468
68146|Bibliographisches Institut GmbH|49.498|8.494
68147|SV Sparkassen-Versicherung Baden-Württemberg Holding AG|49.476|8.471
68148|Südwestrundfunk|49.493|8.481
68149|Sozialamt Stadt Mannheim|49.484|8.466
68150|Finanzamt Mannheim Stadt|49.468|8.487
68151|Bender Buchhandel|49.488|8.468
68156|Agentur für Arbeit Mannheim|49.485|8.466
68159|Mannheim|49.493|8.465
68161|Mannheim|49.487|8.470
68163|Mannheim|49.488|8.465
68165|Mannheim|49.477|8.482
68167|Mannheim|49.500|8.494
68169|Mannheim|49.503|8.469
68197|Phoenix Pharmahandel GmbH & CoKG|49.460|8.497
68199|Mannheim|49.460|8.488
68219|Mannheim|49.488|8.465
68229|Mannheim|49.488|8.465
68239|Mannheim|49.488|8.465
68259|Mannheim|49.490|8.534
68298|Roche Diagnostics GmbH|49.529|8.469
68299|Daimler AG Mercedes-Benz Werk Mannheim|49.517|8.478
68300|Asea Brown Boveri (ABB)|49.506|8.507
68301|Bopp & Reuther Sicherheits- und Regelarmaturen GmbH|49.530|8.477
68302|AVG|49.504|8.509
68305|Mannheim|49.526|8.496
68307|Mannheim|49.546|8.449
68309|Mannheim|49.512|8.532
68517|Viernheimer Tageblatt|49.538|8.584
68519|Viernheim|49.540|8.578
68526|Ladenburg|49.473|8.609
68535|Edingen-Neckarhausen|49.457|8.606
68542|Heddesheim|49.506|8.604
68549|Ilvesheim|49.474|8.567
68619|Amtsgericht|49.597|8.469
68623|Lampertheim|49.598|8.473
68642|Bürstadt|49.643|8.459
68647|Biblis|49.692|8.459
68649|Groß-Rohrheim|49.721|8.483
68721|Zeneca GmbH|49.383|8.575
68723|Schwetzingen|49.382|8.583
68753|Waghäusel|49.250|8.513
68764|Krämer Pferdesport GmbH & Co. KG|49.333|8.536
68766|Hockenheim|49.323|8.552
68775|Ketsch|49.368|8.531
68782|Brühl|49.397|8.534
68789|Sankt Leon-Rot|49.266|8.618
68794|Oberhausen-Rheinhausen|49.274|8.472
68799|Reilingen|49.298|8.564
68804|Altlußheim|49.302|8.499
68809|Neulußheim|49.298|8.518
69108|Agentur für Arbeit Heidelberg|49.403|8.684
69110|Verivox GmbH|49.401|8.672
69111|Berufsgenossenschaft Rohstoffe und chemische Industrie|49.406|8.683
69112|Techniker Krankenkasse Geschäftsstelle Heidelberg|49.407|8.682
69113|SRH Shared Services GmbH|49.405|8.676
69115|Heidelberg|49.406|8.687
69117|Heidelberg|49.410|8.694
69118|Heidelberg|49.419|8.735
69120|Heidelberg|49.417|8.676
69121|Heidelberg|49.432|8.682
69123|Heidelberg|49.417|8.700
69124|Heidelberg|49.383|8.666
69126|Heidelberg|49.376|8.691
69151|Neckargemünd|49.389|8.796
69159|Heidelberger Druckmaschinen AG Werk Wiesloch|49.288|8.660
69168|Wiesloch|49.295|8.698
69181|Leimen|49.347|8.687
69189|SAP AG Walldorf|49.293|8.642
69190|Walldorf|49.306|8.642
69198|Schriesheim|49.474|8.664
69207|Sandhausen|49.343|8.659
69214|Eppelheim|49.402|8.636
69221|Dossenheim|49.450|8.675
69226|Nußloch|49.324|8.696
69231|Rauenberg|49.269|8.703
69234|Dielheim|49.284|8.738
69239|Neckarsteinach|49.407|8.843
69242|Mühlhausen|49.249|8.727
69245|Bammental|49.356|8.779
69250|Schönau|49.437|8.809
69251|Gaiberg|49.366|8.750
69253|Heiligkreuzsteinach|49.483|8.795
69254|Malsch|49.247|8.683
69256|Mauer|49.341|8.800
69257|Wiesenbach|49.361|8.804
69259|Wilhelmsfeld|49.471|8.754
69412|Eberbach|49.467|8.990
69427|Mudau|49.534|9.204
69429|Waldbrunn|49.459|9.092
69434|Heddesbach|49.463|8.862
69436|Schönbrunn|49.411|8.928
69437|Neckargerach|49.400|9.067
69439|Zwingenberg|49.419|9.041
69465|Freudenberg & Co.|49.554|8.664
69469|Weinheim|49.549|8.667
69483|Wald-Michelbach|49.570|8.832
69488|Birkenau|49.562|8.707
69493|Hirschberg an der Bergstraße|49.506|8.666
69502|Hemsbach|49.591|8.648
69509|Mörlenbach|49.599|8.735
69514|Laudenbach|49.613|8.654
69517|Gorxheimertal|49.532|8.729
69518|Abtsteinach|49.537|8.787
70131|LBS Süd Landesbausparkasse Süd|48.785|9.176
70134|Generali Deutschland Versicherung AG|48.772|9.164
70135|Stuttgarter Lebensversicherung a.G|48.770|9.156
70136|UniCredit Bank AG|48.776|9.175
70137|HUK-Coburg|48.778|9.167
70138|DPV Direct GmbH|48.778|9.169
70139|Sparda Bank Baden-Württemberg eG|48.786|9.181
70140|Commerzbank AG|48.782|9.177
70141|Finanzamt Stuttgart 2|48.773|9.168
70143|Deutsche Post AG NL Renten Service|48.825|9.274
70144|Landesbank Baden-Württemberg|48.786|9.181
70145|Agentur für Arbeit Stuttgart|48.794|9.190
70146|Familienkasse Baden-Württemberg-Ost|48.791|9.199
70148|Postbank Niederlassung Stuttgart|48.778|9.177
70149|SüdFactoring GmbH|48.788|9.184
70150|SWR|48.794|9.204
70151|Allianz Lebensversicherungs-AG|48.771|9.168
70152|Allianz ONE-Business Solutions GmbH Verwaltungspost|48.776|9.185
70153|AOK - Die Gesundheitskasse Stuttgart|48.802|9.185
70154|Amtsgericht -Mahnabteilung-|48.787|9.190
70155|SüdLeasing GmbH|48.788|9.184
70158|Statistisches Landesamt|48.764|9.161
70161|Landeshauptstadt Stuttgart|48.775|9.178
70162|Motor Presse Stuttgart GmbH & Co. KG|48.779|9.171
70166|HALLESCHE Krankenversicherung a.G.|48.748|9.166
70167|EnBW Service GmbH|48.782|9.178
70168|Deutsche Post AG SNL Rechnungswesen Querschnitt Stuttgart|48.780|9.178
70171|Hauptzollamt Stuttgart Zentralstellen|48.789|9.209
70173|Stuttgart Stuttgart-Mitte|48.773|9.180
70174|Stuttgart Stuttgart-Nord|48.783|9.183
70176|Stuttgart|48.774|9.164
70178|Stuttgart Stuttgart-Süd|48.770|9.170
70180|Stuttgart Stuttgart-Süd|48.765|9.176
70182|Stuttgart|48.771|9.183
70184|Stuttgart Stuttgart-Ost|48.767|9.183
70186|Stuttgart Stuttgart-Ost|48.769|9.194
70188|Stuttgart Stuttgart-Ost|48.782|9.208
70190|Stuttgart|48.782|9.202
70191|Stuttgart Stuttgart-Nord|48.797|9.183
70192|Stuttgart|48.798|9.183
70193|Stuttgart Stuttgart-West|48.774|9.164
70195|Stuttgart Botnang|48.771|9.157
70197|Stuttgart|48.767|9.166
70199|Stuttgart Stuttgart-Süd|48.764|9.168
70320|Mercedes-Benz Bank AG|48.810|9.181
70322|Daimler AG|48.785|9.241
70323|Kodak AG|48.767|9.248
70324|Unfallkasse Baden-Württemberg|48.764|9.259
70327|Stuttgart Rotenberg|48.773|9.251
70329|Stuttgart|48.766|9.265
70345|Alliance Healthcare Deutschland GmbH|48.823|9.224
70363|Staatliche Lotterie-Einnahme Werner Peters OHG|48.800|9.220
70365|SPARKASSEN-VERSICHERUNG|48.810|9.191
70366|Staatliche Lotterie-Einnahme Glöckle|48.800|9.220
70367|Glöckle Staatliche Lotterie-Einnahme|48.800|9.220
70369|ACE Auto Club Europa e.V.|48.802|9.224
70372|Stuttgart Bad Cannstatt|48.804|9.216
70374|Stuttgart|48.806|9.214
70376|Stuttgart Burgholzhof|48.810|9.213
70378|Stuttgart|48.837|9.227
70429|Deutsche Rentenversicherung Baden-Württemberg|48.843|9.212
70431|ADP Employer Services GmbH|48.838|9.189
70432|Wolff & Müller Holding GmbH & Co. KG Serviceeinheiten|48.833|9.162
70435|Stuttgart|48.800|9.174
70437|Stuttgart Mönchfeld|48.836|9.193
70439|Stuttgart Stammheim|48.838|9.154
70464|Robert Bosch GmbH|48.817|9.166
70465|Robert Bosch GmbH Renningen|48.776|8.905
70466|Coperion GmbH Stuttgart|48.814|9.174
70467|Postbeamtenkrankenkasse|48.802|9.224
70469|Stuttgart Feuerbach|48.810|9.168
70494|R + V Versicherung|48.822|9.096
70496|ERIKS Deutschland GmbH Regional Center Stuttgart|48.825|9.101
70499|Stuttgart Zuffenhausen|48.812|9.112
70537|ENBW Energie Baden-Württemberg AG Infrastruktur Standort Stuttgart|48.712|9.168
70538|Robert Bosch Power Tools GmbH|48.697|9.143
70539|DEKRA Automobil GmbH|48.720|9.130
70545|mobilcom-debitel AG|48.739|9.111
70546|Daimler AG|48.724|9.170
70547|Deutscher Sparkassen Verlag GmbH|48.725|9.123
70549|W. Kohlhammer GmbH|48.722|9.119
70550|Universität Stuttgart|48.745|9.104
70551|Süddeutsche Metall-Berufsgenossenschaft|48.729|9.110
70552|Volksfürsorge Schadenzentrum|48.776|9.163
70556|Generali Schadenbüro|48.776|9.163
70560|Deutsche Bibelgesellschaft|48.730|9.149
70563|Stuttgart Vaihingen|48.729|9.146
70565|Stuttgart Möhringen|48.722|9.136
70567|Stuttgart Möhringen|48.726|9.153
70569|Stuttgart Büsnau|48.744|9.120
70593|Universität Hohenheim|48.712|9.214
70594|Eugen Ulmer KG|48.710|9.199
70597|Stuttgart Hoffeld|48.744|9.163
70599|Stuttgart Asemwald|48.715|9.205
70619|Stuttgart Heumaden|48.747|9.213
70627|Landesmesse Stuttgart GmbH|48.694|9.192
70628|Schenker Eurocargo (Deutschland) AG|48.694|9.192
70629|Stuttgart Flughafen|48.725|9.198
70637|Deutsche Post AG Direkt Marketing Center|48.815|9.164
70640|Deutsche Post AG Niederlassung BRIEF Stuttgart|48.824|9.298
70644|Postbeamtenkrankenkasse|48.802|9.224
70730|Landesamt für Besoldung und Versorgung Baden-Württemberg|48.821|9.268
70731|Bauhelden Media GmbH & Co. KG|48.820|9.270
70732|Statistisches Landesamt|48.764|9.161
70734|Fellbach|48.809|9.279
70736|Fellbach|48.824|9.272
70764|Robert Bosch PowerTools GmbH & Co.KG|48.697|9.143
70765|Konradin Business GmbH|48.696|9.145
70766|Minol Messtechnik W. Lehmann GmbH & Co. KG|48.696|9.161
70767|RTS Rieger Team, Werbeagentur|48.697|9.144
70768|MultiBus AG|48.673|9.178
70769|Mövenpick Deutschland GmbH für das Gastgewerbe|48.695|9.166
70771|Leinfelden-Echterdingen|48.694|9.168
70788|Dataplace GmbH|48.660|9.226
70790|HLS Leasinggesellschaft für Mobilien mbH|48.667|9.222
70791|HERMA GmbH|48.658|9.223
70792|Burr-Brown International GmbH|48.654|9.215
70794|Filderstadt|48.657|9.220
70801|Wüstenrot & Württembergische AG|48.862|9.188
70803|DLC Kornwestheim GmbH & Co.KG|48.856|9.179
70804|Arvato Direct Services Stuttgart GmbH|48.862|9.179
70806|Kornwestheim|48.862|9.186
70821|VBH Deutschland GmbH NL Korntal-Münchingen|48.850|9.110
70822|Licht im Osten|48.848|9.118
70825|Korntal-Münchingen|48.817|9.117
70836|Plan-Industriefahrzeuge GmbH & Co. KG|48.804|9.073
70839|Gerlingen|48.800|9.063
71028|Emil Kriegbaum GmbH u. Co. KG|48.685|8.984
71029|Moog GmbH|48.683|9.000
71032|Böblingen|48.682|9.012
71034|Böblingen|48.690|8.970
71058|AOK - Die Gesundheitskasse|48.707|8.998
71060|Sindelfinger/Böblinger Zeitung|48.706|9.009
71063|Sindelfingen|48.709|8.999
71065|Sindelfingen|48.702|9.022
71067|Sindelfingen|48.723|9.008
71069|Sindelfingen|48.717|8.968
71083|Herrenberg|48.595|8.867
71087|Hänssler-Verlag GmbH|48.631|9.031
71088|Holzgerlingen|48.640|9.011
71093|Weil im Schönbuch|48.623|9.063
71101|Schönaich|48.659|9.060
71106|Magstadt|48.745|8.967
71111|Waldenbuch|48.638|9.133
71116|Gärtringen|48.642|8.901
71120|Grafenau|48.708|8.918
71125|Mayfair Edition GmbH|48.524|8.843
71126|Gäufelden|48.550|8.817
71131|Jettingen|48.575|8.787
71134|Aidlingen|48.678|8.895
71137|IBM Deutschland GmbH|48.652|8.947
71139|Ehningen|48.659|8.941
71144|Steinenbronn|48.667|9.117
71148|Wellness Direct GmbH|48.524|8.843
71149|Bondorf|48.521|8.837
71154|Nufringen|48.623|8.890
71155|Altdorf|48.631|8.996
71157|Hildrizhausen|48.624|8.966
71159|Mötzingen|48.533|8.774
71226|Amtsgericht Leonberg|48.797|9.013
71229|Leonberg|48.800|9.017
71252|Gretsch-Unitas GmbH Baubeschläge|48.821|9.067
71254|Ditzingen|48.827|9.067
71261|Verlag Nussbaum|48.755|8.869
71263|Weil der Stadt|48.749|8.872
71272|Renningen|48.770|8.939
71277|Rutesheim|48.808|8.945
71282|Hemmingen|48.867|9.033
71287|Weissach|48.847|8.928
71292|Friolzheim|48.833|8.833
71296|Heimsheim|48.807|8.867
71297|Mönsheim|48.867|8.867
71299|Wimsheim|48.850|8.833
71327|Agentur für Arbeit Waiblingen|48.826|9.310
71328|Agentur für Arbeit Waiblingen|48.829|9.310
71332|Waiblingen|48.828|9.313
71334|Waiblingen|48.843|9.310
71336|Waiblingen|48.833|9.300
71361|Alfred Kärcher Vertriebs-GmbH|48.873|9.389
71364|Winnenden|48.876|9.398
71384|Weinstadt|48.809|9.377
71394|Kernen im Remstal|48.807|9.322
71397|Leutenbach|48.888|9.393
71404|Korb|48.843|9.363
71409|Schwaikheim|48.877|9.350
71520|Finanzamt|48.948|9.432
71522|Backnang|48.947|9.437
71540|Murrhardt|48.982|9.570
71543|Wüstenrot|49.060|9.388
71546|Aspach|48.967|9.400
71549|Auenwald|48.933|9.500
71554|Weissach im Tal|48.930|9.477
71560|Sulzbach an der Murr|49.003|9.500
71563|Affalterbach|48.923|9.324
71566|Althütte|48.916|9.570
71570|Oppenweiler|48.983|9.459
71573|Allmersbach im Tal|48.907|9.468
71576|Burgstetten|48.928|9.372
71577|Großerlach|49.054|9.514
71579|Spiegelberg|49.041|9.444
71629|Agentur für Arbeit Ludwigsburg|48.890|9.195
71630|Wüstenrot Grundstücksverwertungs- Gesellschaft mbH|48.883|9.190
71631|AOK - Die Gesundheitskasse Ludwigsburg-Bietigheim|48.895|9.201
71632|mhplus Betriebskrankenkasse|48.890|9.185
71634|Ludwigsburg|48.908|9.178
71636|Ludwigsburg|48.890|9.175
71638|Ludwigsburg|48.891|9.190
71640|Ludwigsburg|48.892|9.218
71642|Ludwigsburg|48.907|9.217
71665|Vaihingen an der Enz|48.936|8.960
71672|Marbach am Neckar|48.970|9.329
71679|Asperg|48.905|9.135
71686|Remseck am Neckar|48.878|9.267
71691|Freiberg am Neckar|48.932|9.202
71696|Möglingen|48.887|9.127
71701|Schwieberdingen|48.876|9.074
71706|Markgröningen|48.905|9.081
71711|Murr|48.963|9.271
71717|Beilstein|49.039|9.315
71718|Billensbach|49.062|9.367
71720|Oberstenfeld|49.026|9.321
71723|Großbottwar|49.002|9.293
71726|Benningen am Neckar|48.947|9.242
71729|Erdmannhausen|48.943|9.296
71732|Tamm|48.920|9.116
71735|Eberdingen|48.879|8.965
71737|Kirchberg an der Murr|48.943|9.341
71739|Oberriexingen|48.926|9.027
72070|Tübingen|48.524|9.018
72072|Tübingen|48.517|9.058
72074|Tübingen|48.531|9.070
72076|Tübingen|48.537|9.054
72105|TeamBank AG|48.473|8.947
72108|Rottenburg am Neckar|48.480|8.950
72116|Mössingen|48.406|9.054
72119|Ammerbuch|48.553|8.972
72124|Pliezhausen|48.559|9.207
72127|Kusterdingen|48.523|9.120
72131|Ofterdingen|48.417|9.033
72135|Dettenhausen|48.608|9.100
72138|Kirchentellinsfurt|48.533|9.147
72141|Walddorfhäslach|48.587|9.181
72144|Dußlingen|48.454|9.056
72145|Hirrlingen|48.413|8.887
72147|Nehren|48.431|9.070
72149|Neustetten|48.483|8.883
72160|Horb am Neckar|48.489|8.673
72172|Sulz am Neckar|48.362|8.633
72175|Dornhan|48.350|8.509
72178|Waldachtal|48.500|8.567
72181|Starzach|48.433|8.817
72184|Eutingen im Gäu|48.483|8.750
72186|Empfingen|48.393|8.710
72189|Vöhringen|48.334|8.664
72200|Agentur für Arbeit Nagold|48.553|8.726
72202|Nagold|48.550|8.724
72213|Altensteig|48.587|8.604
72218|Wildberg|48.623|8.745
72221|Haiterbach|48.521|8.644
72224|Ebhausen|48.583|8.683
72226|Simmersfeld|48.617|8.517
72227|Egenhausen|48.567|8.617
72229|Rohrdorf|48.567|8.700
72250|Freudenstadt|48.467|8.414
72270|Baiersbronn|48.503|8.377
72275|Alpirsbach|48.345|8.402
72280|Dornstetten|48.472|8.498
72285|Pfalzgrafenweiler|48.526|8.566
72290|Loßburg|48.400|8.450
72291|Betzweiler-Wälde|48.367|8.483
72293|Glatten|48.443|8.511
72294|Grömbach|48.573|8.545
72296|Schopfloch|48.455|8.551
72297|Seewald|48.592|8.418
72299|Wörnersberg|48.567|8.567
72332|Agentur für Arbeit Balingen|48.272|8.854
72334|Landratsamt Zollernalbkreis|48.274|8.853
72336|Balingen|48.275|8.855
72348|Rosenfeld|48.286|8.724
72351|Geislingen|48.288|8.812
72355|Schömberg|48.210|8.759
72356|Dautmergen|48.242|8.741
72358|Dormettingen|48.237|8.773
72359|Dotternhausen|48.228|8.792
72361|Hausen am Tann|48.198|8.836
72362|Nusplingen|48.133|8.892
72364|Obernheim|48.163|8.861
72365|Ratshausen|48.194|8.795
72367|Weilen unter den Rinnen|48.190|8.765
72369|Zimmern unter der Burg|48.221|8.719
72379|Hechingen|48.352|8.963
72393|Burladingen|48.291|9.113
72401|Haigerloch|48.366|8.804
72406|Bisingen|48.310|8.917
72411|Bodelshausen|48.389|8.977
72414|Rangendingen|48.382|8.889
72415|Grosselfingen|48.332|8.887
72417|Jungingen|48.328|9.041
72419|Neufra|48.248|9.183
72458|Albstadt|48.214|9.026
72459|Albstadt|48.217|9.017
72461|Albstadt|48.251|9.018
72469|Meßstetten|48.183|8.966
72474|Winterlingen|48.183|9.117
72475|Bitz|48.244|9.091
72477|Schwenningen|48.100|9.000
72479|Straßberg|48.178|9.091
72488|Sigmaringen|48.088|9.230
72501|Gammertingen|48.252|9.223
72505|Krauchenwies|48.017|9.248
72510|Stetten am kalten Markt|48.117|9.083
72511|Bingen|48.111|9.272
72513|Hettingen|48.216|9.232
72514|Inzigkofen|48.070|9.180
72516|Scheer|48.073|9.295
72517|Sigmaringendorf|48.066|9.262
72519|Veringenstadt|48.185|9.211
72525|Münsingen|48.411|9.497
72531|Hohenstein Bernloch|48.347|9.333
72532|Gomadingen|48.400|9.391
72534|Hayingen|48.275|9.478
72535|Heroldstatt Sontheim|48.447|9.668
72537|Mehrstetten|48.376|9.566
72539|Pfronstetten|48.276|9.360
72555|Metzingen|48.537|9.283
72574|Bad Urach|48.491|9.400
72581|Dettingen an der Erms|48.531|9.345
72582|Grabenstetten|48.524|9.461
72584|Hülben|48.520|9.408
72585|Riederich|48.560|9.269
72587|Römerstein Donnstetten|48.496|9.547
72589|Westerheim|48.515|9.624
72622|Nürtingen|48.626|9.342
72631|Aichtal|48.633|9.267
72636|Frickenhausen|48.593|9.360
72639|Neuffen|48.555|9.376
72644|Oberboihingen|48.650|9.367
72649|Wolfschlugen|48.650|9.283
72654|Neckartenzlingen|48.590|9.235
72655|Altdorf|48.594|9.272
72657|Altenriet|48.591|9.222
72658|Bempflingen|48.572|9.268
72660|Beuren|48.569|9.404
72661|Grafenberg|48.565|9.302
72663|Großbettlingen|48.590|9.308
72664|Kohlberg|48.558|9.336
72666|Neckartailfingen|48.612|9.264
72667|Schlaitdorf|48.604|9.223
72669|Unterensingen|48.654|9.358
72757|Kreiskliniken Reutlingen GmbH c/o Klinikum am Steinenberg|48.491|9.211
72758|Agentur für Arbeit Reutlingen|48.487|9.223
72760|Reutlingen|48.509|9.204
72762|Reutlingen|48.484|9.194
72764|Reutlingen|48.493|9.213
72766|Reutlingen|48.511|9.223
72768|Reutlingen|48.483|9.217
72770|Reutlingen|48.494|9.167
72780|Deutsche Post AG Niederlassung BRIEF Reutlingen|48.496|9.148
72781|Verlag Das Beste GmbH Reader's Digest Deutschland|48.788|9.180
72793|Pfullingen|48.465|9.228
72800|Eningen unter Achalm|48.487|9.259
72805|Lichtenstein|48.440|9.253
72810|Gomaringen|48.453|9.096
72813|Sankt Johann|48.483|9.317
72818|Trochtelfingen|48.308|9.245
72820|Sonnenbühl|48.383|9.183
72827|Wannweil|48.517|9.150
72829|Engstingen Kleinengstingen|48.391|9.295
73025|Agentur für Arbeit Göppingen|48.703|9.659
73027|Innungskrankenkasse Göppingen|48.700|9.658
73033|Göppingen|48.708|9.651
73035|Göppingen|48.700|9.667
73037|Göppingen|48.696|9.665
73047|Deutsche Post AG Niederlassung BRIEF Göppingen|48.690|9.728
73054|Eislingen/Fils|48.694|9.701
73061|Ebersbach an der Fils|48.716|9.524
73066|Uhingen|48.705|9.586
73072|Donzdorf|48.685|9.810
73079|Süßen|48.679|9.755
73084|Salach|48.692|9.737
73087|Boll|48.644|9.613
73092|Heiningen|48.662|9.650
73095|Albershausen|48.691|9.565
73098|Rechberghausen|48.731|9.644
73099|Adelberg|48.762|9.600
73101|Aichelberg|48.636|9.564
73102|Birenbach|48.747|9.661
73104|Börtlingen|48.754|9.632
73105|Dürnau|48.641|9.635
73107|Eschenbach|48.653|9.670
73108|Gammelshausen|48.640|9.651
73110|Hattenhofen|48.666|9.575
73111|Lauterstein|48.710|9.865
73113|Ottenbach|48.736|9.748
73114|Schlat|48.653|9.706
73116|Wäschenbeuren|48.760|9.687
73117|Wangen|48.729|9.612
73119|Zell unter Aichelberg|48.649|9.571
73207|Plochingen|48.711|9.419
73227|cisbox GmbH|48.624|9.451
73228|BKK Scheufelen|48.646|9.441
73230|Kirchheim unter Teck|48.647|9.454
73235|Weilheim an der Teck|48.616|9.537
73240|Wendlingen am Neckar|48.671|9.376
73249|Wernau|48.693|9.415
73252|Lenningen|48.558|9.466
73257|Köngen|48.683|9.367
73262|Reichenbach an der Fils|48.710|9.464
73265|Dettingen unter Teck|48.617|9.450
73266|Bissingen an der Teck|48.599|9.492
73268|Erkenbrechtsweiler|48.557|9.432
73269|Hochdorf|48.693|9.465
73271|Holzmaden|48.633|9.517
73272|Neidlingen|48.579|9.565
73274|Notzingen|48.671|9.457
73275|Ohmden|48.646|9.527
73277|Owen|48.587|9.450
73278|Schlierbach|48.674|9.518
73309|WMF Group GmbH|48.621|9.831
73312|Geislingen an der Steige Türkheim|48.616|9.827
73326|Deggingen|48.597|9.719
73329|Kuchen|48.636|9.800
73333|Gingen an der Fils|48.660|9.781
73337|Bad Überkingen|48.600|9.796
73340|Amstetten|48.579|9.874
73342|Bad Ditzenbach|48.588|9.704
73344|Gruibingen|48.595|9.644
73345|Hohenstadt|48.547|9.674
73347|Mühlhausen im Täle|48.567|9.650
73349|Wiesensteig|48.561|9.625
73425|Agentur für Arbeit Aalen|48.834|10.093
73427|Kreissparkasse Ostalb|48.795|9.802
73428|RUD Ketten Rieger & Dietz GmbH & Co.KG|48.837|10.094
73430|Aalen|48.841|10.093
73431|Aalen|48.822|10.065
73432|Aalen|48.833|10.100
73433|Aalen|48.864|10.104
73434|Aalen|48.833|10.100
73441|Bopfingen|48.858|10.354
73446|Owema|48.783|10.102
73447|Oberkochen|48.784|10.105
73450|Neresheim|48.755|10.330
73453|Abtsgmünd|48.895|10.002
73457|Essingen|48.809|10.028
73460|Hüttlingen|48.893|10.101
73463|Westhausen|48.883|10.183
73466|Lauchheim|48.871|10.242
73467|Kirchheim am Ries|48.879|10.400
73469|Riesbürg|48.850|10.433
73477|Landgericht|48.962|10.131
73479|Ellwangen (Jagst)|48.962|10.155
73485|Unterschneidheim|48.933|10.367
73486|Adelmannsfelden|48.955|10.005
73488|Ellenberg|49.017|10.217
73489|Jagstzell|49.031|10.098
73491|Neuler|48.928|10.069
73492|Rainau|48.933|10.150
73494|Rosenberg|49.019|10.030
73495|Stödtlen|49.000|10.300
73497|Tannhausen|48.979|10.361
73499|Wört|49.031|10.272
73520|BARMER|48.782|9.851
73521|BARMER|48.782|9.851
73522|Stauferklinik Schwäbisch Gmünd|48.800|9.801
73524|BARMER|48.782|9.851
73525|Schwäbisch Gmünd|48.799|9.799
73527|Schwäbisch Gmünd|48.833|9.809
73529|Schwäbisch Gmünd|48.785|9.818
73538|Triumph International GmbH|48.787|9.937
73540|Heubach|48.793|9.934
73547|Lorch|48.798|9.691
73550|Waldstetten|48.766|9.821
73553|Alfdorf|48.844|9.719
73557|Mutlangen|48.826|9.797
73560|Böbingen an der Rems|48.820|9.921
73563|Mögglingen|48.823|9.963
73565|Spraitbach|48.881|9.762
73566|Bartholomä|48.754|9.988
73568|Durlangen|48.856|9.796
73569|Obergröningen|48.891|9.890
73571|Göggingen|48.861|9.884
73572|Heuchlingen|48.852|9.944
73574|Iggingen|48.832|9.879
73575|Leinzell|48.849|9.877
73577|Ruppertshofen|48.883|9.815
73579|Schechingen|48.873|9.917
73614|Schorndorf|48.805|9.527
73630|Remshalden|48.815|9.424
73635|Rudersberg|48.885|9.529
73642|Welzheim|48.877|9.634
73650|Winterbach|48.799|9.479
73655|Plüderhausen|48.799|9.596
73660|Urbach|48.817|9.577
73663|Berglen|48.867|9.467
73666|Baltmannsweiler|48.742|9.449
73667|Kaisersbach|48.930|9.639
73669|Lichtenwald|48.750|9.483
73726|Bechtle Graphische Betriebe und Verlagsgesellschaft GmbH & Co. KG|48.736|9.314
73728|Esslingen am Neckar|48.739|9.306
73730|Esslingen am Neckar|48.732|9.325
73732|Esslingen am Neckar|48.769|9.312
73733|Esslingen am Neckar|48.750|9.300
73734|Esslingen am Neckar|48.736|9.298
73760|Ostfildern|48.727|9.249
73765|Neuhausen auf den Fildern|48.683|9.283
73770|Denkendorf|48.696|9.317
73773|Aichwald|48.750|9.387
73776|Altbach|48.723|9.381
73779|Deizisau|48.712|9.386
74064|Stadt Heilbronn|49.141|9.218
74065|Fiat Automobil AG|49.164|9.216
74066|FCA Bank Deutschland GmbH Personalabteilung|49.162|9.216
74067|Bestfoods Deutschland GmbH & Co. OHG|49.132|9.217
74068|Agentur für Arbeit Heilbronn|49.135|9.213
74071|GDF Suez Energy Services Germany GmbH|50.923|6.871
74072|Heilbronn|49.142|9.223
74074|Heilbronn|49.129|9.221
74076|Heilbronn|49.162|9.219
74078|Heilbronn|49.157|9.175
74080|Heilbronn|49.139|9.195
74081|Heilbronn|49.124|9.197
74099|Deutsche Post AG Niederlassung BRIEF Heilbronn|49.181|9.155
74166|Kaufland Dienstleistung GmbH & Co. KG|49.172|9.223
74167|Lidl Stiftung & Co. KG|49.183|9.236
74168|Dialog-Service-Center GmbH|49.182|9.233
74169|arvato direct services Neckarsulm GmbH|49.183|9.217
74170|PVS Fulfillment-Service GmbH|49.194|9.233
74172|Neckarsulm|49.189|9.225
74177|Bad Friedrichshall|49.234|9.214
74182|Obersulm|49.136|9.377
74189|Weinsberg|49.151|9.288
74193|Schwaigern|49.145|9.055
74196|Neuenstadt am Kocher|49.235|9.332
74199|Untergruppenbach|49.089|9.275
74206|Bad Wimpfen|49.230|9.156
74211|Leingarten|49.146|9.117
74214|Schöntal|49.352|9.509
74219|Möckmühl|49.325|9.358
74223|Flein|49.103|9.211
74226|Nordheim|49.109|9.128
74229|Oedheim|49.240|9.253
74232|Abstatt|49.068|9.291
74235|Erlenbach|49.172|9.268
74238|Krautheim|49.388|9.636
74239|Hardthausen am Kocher|49.259|9.389
74243|Langenbrettach|49.217|9.405
74245|Löwenstein|49.096|9.380
74246|Eberstadt|49.180|9.321
74248|Ellhofen|49.147|9.322
74249|Jagsthausen|49.311|9.468
74251|Lehrensteinsfeld|49.131|9.327
74252|Massenbachhausen|49.178|9.043
74254|Offenau|49.246|9.161
74255|Roigheim|49.365|9.340
74257|Untereisesheim|49.211|9.202
74259|Widdern|49.318|9.422
74319|Dürr Systems AG|48.955|9.132
74321|Bietigheim-Bissingen|48.944|9.117
74336|Brackenheim|49.078|9.066
74337|Botenheim|49.065|9.064
74343|Sachsenheim|48.958|9.071
74348|Lauffen am Neckar|49.073|9.146
74354|Besigheim|48.998|9.143
74357|Bönnigheim|49.040|9.094
74360|Ilsfeld|49.056|9.246
74363|Güglingen|49.066|9.002
74366|Kirchheim am Neckar|49.045|9.142
74369|Löchgau|49.004|9.106
74372|Sersheim|48.967|9.017
74374|Zaberfeld|49.056|8.927
74376|Gemmrigheim|49.028|9.156
74379|Ingersheim|48.961|9.176
74382|Neckarwestheim|49.047|9.190
74385|Pleidelsheim|48.959|9.203
74388|Talheim|49.083|9.193
74389|Cleebronn|49.045|9.037
74391|Erligheim|49.023|9.097
74392|Freudental|49.010|9.059
74394|Hessigheim|48.994|9.186
74395|Mundelsheim|49.001|9.208
74397|Pfaffenhofen|49.064|8.976
74399|Walheim|49.014|9.151
74405|Gaildorf|49.000|9.770
74417|Gschwend|48.933|9.744
74420|Oberrot|49.014|9.667
74423|Obersontheim|49.057|9.899
74424|Bühlertann|49.042|9.909
74426|Bühlerzell|49.003|9.921
74427|Fichtenberg|48.986|9.712
74429|Sulzbach-Laufen|48.967|9.850
74509|Agentur für Arbeit Schwäbisch Hall|49.109|9.735
74520|VR Kreditwerk Hamburg-Schwäbisch Hall AG|49.113|9.746
74523|Schwäbisch Hall|49.111|9.739
74532|Ilshofen|49.170|9.918
74535|Mainhardt|49.076|9.556
74538|Rosengarten|49.083|9.700
74541|Vellberg|49.084|9.879
74542|Braunsbach|49.199|9.791
74544|Michelbach an der Bilz|49.070|9.762
74545|Michelfeld|49.118|9.643
74547|Untermünkheim|49.153|9.734
74549|Wolpertshausen|49.167|9.845
74564|Crailsheim|49.134|10.072
74569|Sigloch Distribution|49.300|9.960
74571|Verlag Das Beste GmbH Versandabteilung|49.300|9.960
74572|Blaufelden|49.298|9.974
74575|Schrozberg|49.345|9.979
74579|Fichtenau|49.067|10.217
74582|Gerabronn|49.252|9.922
74585|Rot am See|49.250|10.017
74586|Frankenhardt|49.083|9.983
74587|eleven teamsports GmbH|49.171|10.080
74588|eleven teamsports GmbH|49.171|10.080
74589|Satteldorf|49.169|10.080
74592|Kirchberg an der Jagst|49.201|9.982
74594|Kreßberg|49.133|10.183
74595|Langenburg|49.254|9.857
74597|Stimpfach|49.061|10.093
74599|Wallhausen|49.210|10.062
74611|Envases Öhringen GmbH|49.202|9.503
74613|Öhringen|49.199|9.507
74626|Bretzfeld|49.179|9.438
74629|Pfedelbach|49.178|9.505
74632|Neuenstein|49.205|9.580
74635|Kupferzell|49.228|9.690
74638|Waldenburg|49.185|9.640
74639|Zweiflingen|49.256|9.518
74650|Adolf Würth GmbH & Co. KG|49.259|9.683
74651|Mustang Bekleidungswerke GmbH & Co.|49.284|9.685
74653|Künzelsau|49.291|9.668
74670|Forchtenberg|49.289|9.560
74673|Mulfingen|49.340|9.801
74676|Niedernhall|49.295|9.616
74677|Dörzbach|49.383|9.707
74679|Weißbach|49.297|9.595
74706|Osterburken|49.430|9.422
74722|Buchen (Odenwald)|49.520|9.324
74731|Walldürn|49.584|9.366
74736|Hardheim|49.612|9.472
74740|Adelsheim|49.401|9.393
74743|Seckach|49.442|9.334
74744|Ahorn|49.508|9.527
74746|Höpfingen|49.602|9.429
74747|Ravenstein|49.394|9.533
74749|Rosenberg|49.456|9.473
74819|AOK Die Gesundheitskasse|49.351|9.145
74821|Mosbach|49.354|9.151
74831|Gundelsheim|49.283|9.160
74832|Bachenau|49.278|9.194
74834|Elztal|49.390|9.211
74838|Limbach|49.462|9.211
74842|Billigheim|49.349|9.254
74847|Obrigheim|49.352|9.091
74850|Schefflenz|49.396|9.273
74855|Haßmersheim|49.300|9.150
74858|Aglasterhausen|49.357|8.987
74861|Neudenau|49.292|9.270
74862|Binau|49.368|9.058
74864|Fahrenbach|49.431|9.151
74865|Neckarzimmern|49.319|9.133
74867|Neunkirchen|49.387|9.011
74869|Schwarzach|49.371|8.983
74887|Stadtverwaltung Sinsheim|49.253|8.877
74889|Sinsheim|49.253|8.879
74903|EOS KSI Inkasso Deutschland GmbH|49.213|9.064
74904|Vulpius-Klinik GmbH|49.238|9.108
74906|Bad Rappenau|49.239|9.102
74909|Meckesheim|49.322|8.819
74912|Kirchardt|49.205|8.992
74915|Waibstadt|49.295|8.918
74918|Angelbachtal|49.233|8.771
74921|Helmstadt-Bargen|49.310|9.000
74924|Neckarbischofsheim|49.296|8.964
74925|Epfenbach|49.339|8.908
74927|Eschelbronn|49.319|8.865
74928|Hüffenhardt|49.292|9.082
74930|Ittlingen|49.191|8.931
74931|Lobbach|49.366|8.892
74933|Neidenstein|49.317|8.885
74934|Reichartshausen|49.355|8.945
74936|Siegelsbach|49.270|9.090
74937|Spechbach|49.346|8.883
74939|Zuzenhausen|49.296|8.822
75013|Schmidt - Bretten GmbH|49.037|8.696
75015|Bretten|49.037|8.707
75031|Eppingen|49.136|8.912
75038|Oberderdingen|49.066|8.803
75045|Walzbachtal|49.026|8.586
75050|Gemmingen|49.156|8.982
75053|Gondelsheim|49.059|8.658
75056|Sulzfeld|49.105|8.856
75057|Kürnbach|49.078|8.846
75059|Zaisenhausen|49.107|8.813
75093|Deutsche Post AG Niederlassung BRIEF Pforzheim|48.912|8.716
75158|Stadtverwaltung|48.891|8.703
75159|AOK-Die Gesundheitskasse Enzkreis und Stadt Pforzheim|48.891|8.692
75162|Sparkasse Pforzheim Calw|48.892|8.699
75166|Diemer GmbH & Co.|48.901|8.669
75169|Fine Goods GmbH & Co.KG|48.876|8.676
75170|Bader GmbH & Co. Großversandhaus|48.893|8.683
75172|Pforzheim|48.892|8.698
75173|Pforzheim|48.883|8.700
75175|Pforzheim|48.892|8.716
75177|Pforzheim|48.883|8.700
75179|Pforzheim|48.901|8.670
75180|Pforzheim|48.870|8.670
75181|Pforzheim|48.885|8.731
75194|Versandhaus Karlheinz Jung GmbH|48.953|8.571
75196|Remchingen|48.951|8.573
75203|Königsbach-Stein|48.966|8.606
75210|Keltern|48.900|8.583
75217|Birkenfeld|48.867|8.633
75223|Niefern-Öschelbronn|48.917|8.783
75228|Ispringen|48.917|8.667
75233|Tiefenbronn|48.824|8.801
75236|Kämpfelbach|48.930|8.645
75239|Eisingen|48.950|8.667
75242|Neuhausen|48.793|8.777
75245|Neulingen|48.967|8.700
75248|Ölbronn-Dürrn|48.967|8.750
75249|Kieselbronn|48.933|8.750
75305|Neuenbürg|48.845|8.596
75323|Bad Wildbad im Schwarzwald|48.750|8.550
75328|Schömberg|48.787|8.645
75331|Engelsbrand|48.833|8.650
75334|Straubenhardt|48.847|8.543
75335|Dobel|48.800|8.500
75337|Enzklösterle|48.666|8.471
75339|Höfen an der Enz|48.800|8.583
75363|Landratsamt|48.716|8.738
75365|Calw|48.714|8.740
75378|Bad Liebenzell|48.774|8.730
75382|Althengstett|48.723|8.794
75385|Bad Teinach-Zavelstein|48.691|8.693
75387|Neubulach|48.661|8.696
75389|Neuweiler|48.667|8.600
75391|Gechingen|48.695|8.829
75392|Deckenpfronn|48.651|8.824
75394|Oberreichenbach|48.733|8.667
75395|Ostelsheim|48.726|8.848
75397|Simmozheim|48.751|8.811
75399|Unterreichenbach|48.825|8.709
75415|Metzler international (Deutschland) AG|48.953|8.854
75417|Mühlacker|48.947|8.837
75428|Illingen|48.956|8.925
75433|Maulbronn|49.000|8.803
75438|Knittlingen|49.025|8.756
75443|Ötisheim|48.967|8.800
75446|Wiernsheim|48.883|8.850
75447|Sternenfels|49.051|8.851
75449|Wurmberg|48.867|8.817
76006|Karlsruhe|49.008|8.420
76070|AOK Baden-Württemberg|49.032|8.358
76073|Regierungspräsidium Karlsruhe Zentrale Bußgeldstelle|49.005|8.438
76088|Familienkasse Baden-Württemberg-West|49.006|8.402
76089|Agentur für Arbeit Karlsruhe|49.003|8.386
76097|AOK- Die Gesundheitskasse BD Mittlerer Oberrhein|49.005|8.396
76098|Generali Versicherung|48.995|8.399
76107|EnBW Contracting GmbH|49.006|8.437
76109|Deutsche Post AG Abt. interServ SNL P&P|49.006|8.402
76110|Deutsche Post AG SCI / Service Center International Business Services|49.006|8.402
76111|Deutsche Post AG SNL Rechnungswesen Accounting Shared Service Center BV|49.005|8.405
76112|Karlsruher Lebensversicherung AG|48.999|8.398
76113|Landeskreditbank|49.011|8.406
76114|Badenia Bausparkasse|48.982|8.370
76115|Heinrich Heine GmbH|48.988|8.373
76117|Allianz Private Krankenversicherung|49.009|8.397
76118|Deutsche Postbank AG Niederlassung Karlsruhe|49.006|8.402
76119|BBBank Karlsruhe|49.010|8.400
76120|MONA GmbH & Co|49.021|8.468
76121|Karlsruher Versicherung AG|48.997|8.379
76122|Deutsche Rentenversicherung Baden-Württemberg|49.005|8.380
76123|Berufsgenossenschaft der Bauwirtschaft Bezirksverwaltung Karlsruhe|49.003|8.381
76124|Stadt Karlsruhe|49.009|8.403
76125|DAK-Gesundheit Hilfsmittelkompetenzzentrum|49.007|8.400
76126|Staatliches Vermessungsamt Bruchsal|49.004|8.401
76127|ZG Raiffeisen eG|49.005|8.403
76128|Allianz Lebensversicherungs-AG|49.008|8.411
76131|Karlsruhe|49.008|8.420
76133|Karlsruhe|49.008|8.398
76135|Karlsruhe|48.991|8.372
76137|Karlsruhe|49.002|8.429
76139|Karlsruhe|49.005|8.386
76147|BADISCHE NEUESTE NACHRICHTEN Badendruck GmbH|49.048|8.391
76149|Karlsruhe|49.040|8.394
76150|Tiefbauamt|49.011|8.385
76180|EnBW Service GmbH|49.006|8.437
76181|Siemens|49.024|8.349
76182|MIRO Mineraloelraffinerie Oberrhein GmbH & Co. KG|49.011|8.351
76185|Karlsruhe|49.011|8.360
76187|Karlsruhe|49.022|8.374
76189|Karlsruhe|49.015|8.352
76199|Karlsruhe|48.966|8.404
76225|Greschbach Industrie- und Verwaltungsbau GmbH|49.000|8.466
76227|Karlsruhe|49.000|8.478
76228|Karlsruhe|49.005|8.386
76229|Karlsruhe|49.005|8.386
76230|dm-drogeriemarkt GmbH & Co KG|48.991|8.469
76240|Versorgungsanstalt des Bundes und der Länder|49.014|8.398
76243|Deutsche Post AG Direkt Marketing Center Karlsruhe|49.006|8.402
76245|Landesbank Baden-Württemberg|49.005|8.414
76246|AachenMünchener Lebensversicherung AG|48.982|8.370
76247|Helvetia Schweizerische Versicherungsgesellschaft AG|49.008|8.406
76248|Deutsche Post AG Niederlassung BRIEF Karlsruhe|49.001|8.359
76249|Deutsche Post AG Nachsendezentrum Karlsruhe|49.001|8.359
76253|Deutsche Post AG Rücksendezentrum Karlsruhe|49.001|8.359
76273|CCI Kosmetik Versand e.K.|48.941|8.391
76275|Ettlingen|48.941|8.408
76287|Rheinstetten|48.968|8.307
76297|Stutensee|49.097|8.490
76307|Karlsbad|48.917|8.500
76314|CTDI GmbH|48.889|8.312
76316|Malsch|48.883|8.333
76327|Pfinztal|49.004|8.521
76332|Bad Herrenalb|48.798|8.436
76337|Waldbronn|48.918|8.492
76344|Eggenstein-Leopoldshafen|49.090|8.399
76351|Linkenheim-Hochstetten|49.132|8.412
76356|Weingarten|49.055|8.527
76359|Marxzell|48.867|8.450
76432|Verlagsunion Pabel-Moewig KG|48.865|8.221
76437|Rastatt|48.858|8.210
76448|Durmersheim|48.933|8.267
76456|Kuppenheim|48.828|8.254
76461|Muggensturm|48.867|8.283
76467|Bietigheim|48.909|8.252
76470|Ötigheim|48.891|8.234
76473|Iffezheim|48.822|8.143
76474|Au am Rhein|48.950|8.233
76476|Bischweier|48.838|8.284
76477|Elchesheim-Illingen|48.933|8.217
76479|Steinmauern|48.901|8.197
76517|GRENKE AG|48.795|8.194
76519|Süd-Westdeutsche Inkasso GmbH|48.778|8.217
76520|Biologische Heilmittel Heel GmbH|48.764|8.238
76521|Rae Haas & Kollegen Rechtsanwaltsgesellschaft mbH|48.778|8.216
76522|SWR-Südwestrundfunk|48.749|8.223
76523|Sonnenverlag GmbH|48.755|8.238
76524|Agis-Verlag GmbH|48.789|8.191
76526|JUVENA PRODUITS DE BEAUTE GmbH|48.783|8.205
76527|InFoScore Consumer Data GmbH|48.778|8.217
76530|Baden-Baden|48.766|8.203
76532|Baden-Baden|48.804|8.131
76534|Baden-Baden|48.715|8.144
76547|Sinzheim|48.767|8.167
76549|Hügelsheim|48.800|8.117
76568|Daimler AG|48.805|8.319
76571|Gaggenau|48.800|8.333
76593|Gernsbach|48.770|8.343
76596|Forbach|48.683|8.350
76597|Loffenau|48.772|8.385
76599|Weisenbach|48.728|8.354
76642|SEW-EURODRIVE GmbH & Co KG|49.123|8.576
76643|Finanzamt|49.125|8.596
76646|Bruchsal|49.124|8.598
76661|Philippsburg|49.232|8.461
76669|Bad Schönborn|49.207|8.644
76676|Graben-Neudorf|49.167|8.492
76684|Östringen|49.219|8.712
76689|Karlsdorf-Neuthard|49.135|8.530
76694|Forst|49.159|8.581
76698|Ubstadt-Weiher|49.163|8.632
76703|Kraichtal|49.140|8.771
76706|Dettenheim|49.172|8.424
76707|Hambrücken|49.190|8.541
76709|Kronau|49.222|8.631
76725|Nolte-Möbel GmbH & Co. KG|49.219|8.371
76726|Germersheim|49.223|8.364
76742|Mercedes-Benz AG|49.049|8.280
76744|Vollmersweiler|49.057|8.168
76751|Jockgrim|49.093|8.275
76756|Bellheim|49.198|8.279
76761|Rülzheim|49.153|8.293
76764|Rheinzabern|49.118|8.278
76767|Hagenbach|49.017|8.250
76768|Berg (Pfalz)|48.983|8.200
76770|Hatzenbühl|49.111|8.245
76771|Hördt|49.166|8.326
76773|Kuhardt|49.146|8.314
76774|Leimersheim|49.124|8.345
76776|Neuburg am Rhein|48.983|8.250
76777|Neupotz|49.118|8.319
76779|Scheibenhardt|48.981|8.140
76825|Sparkasse Südpfalz|49.196|8.117
76826|Gummi-Mayer|49.209|8.125
76828|Agentur für Arbeit Landau in der Pfalz|49.195|8.131
76829|Ranschbach|49.196|8.029
76831|Heuchelheim-Klingen|49.162|8.055
76833|Walsheim|49.237|8.093
76835|Hainfeld|49.248|8.095
76846|Hauenstein|49.192|7.855
76848|Schwanheim|49.175|7.883
76855|Annweiler am Trifels|49.206|7.975
76857|Eußerthal|49.179|7.967
76863|Herxheim bei Landau/Pfalz|49.147|8.238
76865|Rohrbach|49.147|8.138
76870|Kandel|49.083|8.197
76872|Hergersweiler|49.097|8.129
76877|Offenbach an der Queich|49.196|8.198
76878|Hornbach Baumarkt AG|49.215|8.175
76879|Ottersheim|49.222|8.209
76887|Bad Bergzabern|49.100|7.961
76889|Schweighofen|49.099|8.008
76891|Niederschlettenbach|49.096|7.819
77633|Dr. Hall Versand GmbH|48.466|7.879
77642|Agentur für Arbeit Offenburg|48.473|7.978
77644|DKNO GmbH|48.482|7.954
77646|Printus GmbH|48.438|7.932
77647|Markant Handel u. Service GmbH Handelsmarkt GmbH|48.481|7.921
77652|Offenburg|48.477|7.944
77654|Offenburg|48.465|7.956
77656|Offenburg|48.464|7.931
77663|Deutsche Post AG Niederlassung Produktion BRIEF Offenburg|48.482|7.954
77694|Kehl|48.573|7.815
77704|Oberkirch|48.532|8.079
77709|Oberwolfach|48.305|8.216
77716|Hofstetten|48.278|8.089
77723|Gengenbach|48.405|8.014
77728|Oppenau|48.473|8.160
77731|Willstätt|48.541|7.893
77736|Zell am Harmersbach|48.346|8.067
77740|Bad Peterstal-Griesbach|48.433|8.217
77743|Neuried|48.450|7.825
77746|Schutterwald|48.450|7.883
77749|Hohberg|48.417|7.917
77756|Hausach|48.284|8.176
77761|Schiltach|48.289|8.342
77767|Appenweier|48.533|7.983
77770|Durbach|48.493|8.017
77773|Schenkenzell|48.312|8.372
77776|Bad Rippoldsau-Schapbach|48.400|8.333
77781|Biberach|48.333|8.033
77784|Oberharmersbach|48.374|8.125
77787|Nordrach|48.400|8.083
77790|Steinach|48.300|8.050
77791|Berghaupten|48.406|7.987
77793|Gutach (Schwarzwaldbahn)|48.248|8.213
77794|Lautenbach|48.521|8.115
77796|Mühlenbach|48.250|8.117
77797|Ohlsbach|48.432|7.994
77799|Ortenberg|48.452|7.972
77813|UHU GmbH & Co. KG Logistikzentrum Vimbuch|48.695|8.125
77815|Bühl|48.697|8.135
77830|Bühlertal|48.686|8.189
77833|Ottersweier|48.670|8.113
77836|Rheinmünster|48.758|8.050
77839|Lichtenau|48.726|8.005
77855|Achern|48.631|8.076
77866|Rheinau|48.666|7.937
77869|Silvana B.V.|48.581|8.005
77871|Renchen|48.589|8.013
77876|Kappelrodeck|48.592|8.117
77880|Sasbach|48.640|8.094
77883|Ottenhöfen im Schwarzwald|48.567|8.150
77886|Lauf|48.650|8.133
77887|Sasbachwalden|48.617|8.133
77889|Seebach|48.576|8.171
77926|Zalando Logistics SE & Co. KG|48.360|7.813
77929|Deutsche Post AG Niederlassung Produktion Paket Deutschland Lahr|48.350|7.819
77931|Klinikum Lahr|48.339|7.872
77933|Lahr/Schwarzwald|48.337|7.870
77944|Friesenheim|48.367|7.883
77948|Friesenheim|48.367|7.883
77955|Ettenheim|48.257|7.812
77960|Seelbach|48.311|7.941
77963|Schwanau|48.367|7.762
77966|Kappel-Grafenhausen|48.284|7.766
77971|Kippenheim|48.296|7.825
77972|Mahlberg|48.286|7.814
77974|Meißenheim|48.410|7.773
77975|Ringsheim|48.248|7.778
77977|Rust|48.267|7.733
77978|Schuttertal|48.267|7.950
78041|Agentur für Arbeit Villingen-Schwenningen|48.054|8.465
78044|Schwenninger BKK|48.066|8.542
78045|Schwarzwald-Baar Klinikum Villingen-Schwenningen GmbH|48.060|8.458
78046|Volksbank Donau-Neckar eG|48.061|8.534
78048|Villingen-Schwenningen|48.067|8.450
78050|Villingen-Schwenningen|48.067|8.450
78052|Villingen-Schwenningen|48.067|8.450
78054|Villingen-Schwenningen|48.067|8.450
78056|Villingen-Schwenningen|48.067|8.450
78060|Deutsche Post AG Briefzentrum Villingen-Schwenningen|48.071|8.571
78073|Bad Dürrheim|48.021|8.531
78078|Niedereschach|48.133|8.533
78083|Dauchingen|48.090|8.550
78086|Brigachtal|48.017|8.467
78087|Mönchweiler|48.100|8.422
78089|Unterkirnach|48.080|8.366
78098|Triberg|48.136|8.236
78112|Sankt Georgen im Schwarzwald|48.127|8.335
78120|Furtwangen im Schwarzwald|48.052|8.207
78126|Königsfeld im Schwarzwald|48.138|8.420
78132|Hornberg|48.211|8.233
78136|Schonach im Schwarzwald|48.142|8.203
78141|Schönwald im Schwarzwald|48.105|8.204
78144|Tennenbronn|48.190|8.352
78147|Vöhrenbach|48.050|8.300
78148|Gütenbach|48.050|8.150
78166|Donaueschingen|47.955|8.497
78176|Blumberg|47.841|8.533
78183|Hüfingen|47.925|8.488
78187|Geisingen|47.925|8.650
78194|Immendingen|47.933|8.733
78199|Bräunlingen|47.930|8.448
78221|Alusuisse|47.762|8.838
78224|Singen|47.759|8.840
78234|Engen|47.855|8.773
78239|Rielasingen-Worblingen|47.735|8.840
78244|Gottmadingen|47.735|8.777
78247|Hilzingen|47.767|8.783
78250|Tengen|47.821|8.661
78253|Eigeltingen|47.858|8.898
78256|Steißlingen|47.800|8.933
78259|Mühlhausen-Ehingen|47.811|8.812
78262|Gailingen am Hochrhein|47.700|8.750
78266|Büsingen am Hochrhein|47.700|8.683
78267|Aach|47.842|8.854
78269|Volkertshausen|47.817|8.867
78315|Radolfzell am Bodensee|47.742|8.971
78333|Stockach|47.851|9.009
78337|Öhningen|47.662|8.887
78343|Gaienhofen|47.683|8.983
78345|Moos|47.724|8.935
78351|Bodman-Ludwigshafen|47.818|9.055
78354|Sipplingen|47.797|9.097
78355|Hohenfels|47.885|9.108
78357|Mühlingen|47.917|9.017
78359|Orsingen-Nenzingen|47.843|8.959
78454|Agentur für Arbeit Konstanz|47.672|9.159
78455|PaLaGo GmbH|47.673|9.155
78457|Universität Konstanz|47.690|9.188
78458|Helvetisches Münzkontor GmbH Aktion|49.981|9.276
78459|Agentur für Arbeit Konstanz|47.672|9.159
78461|Deutsche Telekom AG Niederlassung Konstanz|47.671|9.181
78462|Konstanz|47.661|9.175
78464|Konstanz|47.672|9.183
78465|Konstanz|47.667|9.183
78467|Konstanz|47.674|9.165
78476|Allensbach|47.715|9.071
78479|Reichenau|47.689|9.063
78532|Tuttlingen|47.985|8.818
78549|Spaichingen|48.075|8.735
78554|Aldingen|48.100|8.700
78559|Gosheim|48.134|8.754
78564|Wehingen|48.139|8.821
78567|Fridingen an der Donau|48.020|8.923
78570|Mühlheim an der Donau|48.031|8.884
78573|Wurmlingen|48.000|8.783
78576|Emmingen-Liptingen|47.933|8.883
78579|Neuhausen ob Eck|47.973|8.928
78580|Bärenthal|48.067|8.933
78582|Balgheim|48.067|8.767
78583|Böttingen|48.100|8.800
78585|Bubsheim|48.117|8.833
78586|Deilingen|48.174|8.785
78588|Denkingen|48.111|8.738
78589|Dürbheim|48.056|8.793
78591|Durchhausen|48.040|8.675
78592|Egesheim|48.117|8.856
78594|Gunningen|48.050|8.700
78595|Hausen ob Verena|48.054|8.725
78597|Irndorf|48.067|8.967
78598|Königsheim|48.100|8.867
78600|Kolbingen|48.052|8.890
78601|Mahlstetten|48.075|8.835
78603|Renquishausen|48.083|8.900
78604|Rietheim-Weilheim|48.017|8.767
78606|Seitingen-Oberflacht|48.017|8.717
78607|Talheim|48.017|8.667
78609|Tuningen|48.033|8.600
78628|Rottweil|48.168|8.627
78647|Trossingen|48.077|8.644
78652|Deißlingen|48.112|8.607
78655|Dunningen|48.212|8.506
78658|Zimmern ob Rottweil|48.167|8.594
78661|Dietingen|48.205|8.649
78662|Bösingen|48.233|8.550
78664|Eschbronn|48.250|8.467
78665|Frittlingen|48.127|8.708
78667|Villingendorf|48.200|8.583
78669|Wellendingen|48.147|8.704
78711|SBK-Siemens-Betriebskrankenkasse Schramberg|48.229|8.384
78713|Schramberg|48.224|8.386
78727|Oberndorf am Neckar|48.300|8.574
78730|Lauterbach|48.233|8.350
78733|Aichhalden|48.267|8.402
78736|Epfendorf|48.250|8.600
78737|Fluorn-Winzeln|48.292|8.492
78739|Hardt|48.183|8.417
79071|CG Car Garantie Versicherungs AG|47.992|7.795
79073|HUK-Coburg|47.996|7.837
79077|AOK - Die Gesundheitskasse|47.999|7.847
79078|Agentur für Arbeit Freiburg|48.003|7.832
79079|Finanzamt Freiburg-Stadt|48.005|7.852
79080|Herder GmbH u. Co. KG Verlag|48.003|7.853
79081|Abfallwirtschaft Landkreis Breisgau Hochschwarzwald|47.999|7.854
79083|Regierungspräsidium Freiburg|47.996|7.852
79084|Amt für Bürgerservice und Informationsverarbeitung|48.001|7.833
79086|Versorgungsamt Freiburg|48.006|7.852
79088|Triaz Waschbär|48.033|7.850
79090|Pfizer Manufacturing Deutschland GmbH Betriebsstätte Freiburg|48.035|7.859
79091|Haufe-Lexware GmbH & Co.KG|47.989|7.790
79093|Triaz GmbH|48.033|7.850
79094|Siemens AG|47.999|7.853
79095|Deutsche Telekom AG NL Freiburg|48.001|7.843
79098|Freiburg im Breisgau|47.994|7.847
79100|Freiburg im Breisgau|47.981|7.833
79102|Freiburg im Breisgau|48.000|7.850
79104|Freiburg im Breisgau|48.010|7.854
79106|Freiburg im Breisgau|48.000|7.850
79108|Freiburg im Breisgau|48.034|7.842
79110|Freiburg im Breisgau|48.021|7.817
79111|Freiburg im Breisgau|47.981|7.796
79112|Freiburg im Breisgau|48.000|7.850
79114|Freiburg im Breisgau|48.002|7.818
79115|Freiburg im Breisgau|47.979|7.822
79117|Freiburg im Breisgau|47.987|7.894
79138|Agentur für Arbeit Freiburg|48.003|7.832
79139|Deutsche Post AG Direkt Marketing Center|47.977|7.829
79140|Deutsche Post AG Niederlassung BRIEF Freiburg|48.039|7.819
79183|Waldkirch|48.096|7.964
79188|Theresienklinik|47.919|7.690
79189|Bad Krozingen|47.917|7.700
79194|Gundelfingen|48.046|7.883
79199|Kirchzarten|47.967|7.950
79206|Breisach am Rhein|48.033|7.583
79211|Denzlingen|48.067|7.883
79215|Elzach|48.186|8.052
79219|Staufen im Breisgau|47.882|7.728
79224|Umkirch|48.033|7.767
79227|Schallstadt|47.959|7.758
79232|March|48.068|7.779
79235|Vogtsburg im Kaiserstuhl|48.083|7.633
79238|Ehrenkirchen|47.916|7.752
79241|Ihringen|48.043|7.648
79244|Münstertal|47.850|7.783
79249|Merzhausen|47.967|7.833
79252|Stegen|47.983|7.967
79254|Oberried|47.933|7.950
79256|Buchenbach|47.961|8.009
79258|Hartheim|47.933|7.633
79261|Gutach im Breisgau|48.117|7.983
79263|Simonswald|48.100|8.053
79268|Bötzingen|48.076|7.725
79271|Sankt Peter|48.015|8.033
79274|Sankt Märgen|48.008|8.093
79276|Reute|48.083|7.817
79279|Vörstetten|48.067|7.850
79280|Au|47.950|7.833
79282|Ballrechten-Dottingen|47.858|7.692
79283|Bollschweil|47.921|7.790
79285|Ebringen|47.958|7.777
79286|Glottertal|48.051|7.963
79288|Gottenheim|48.050|7.733
79289|Horben|47.933|7.867
79291|Merdingen|48.017|7.683
79292|Pfaffenweiler|47.933|7.750
79294|Sölden|47.933|7.817
79295|Sulzburg|47.841|7.708
79297|Winden im Elztal|48.144|8.047
79299|Wittnau|47.950|7.817
79310|BKK Abrechnungszentrum|48.129|7.825
79312|Emmendingen|48.121|7.854
79330|Sommer Verlag GmbH|48.105|7.783
79331|Teningen|48.130|7.812
79336|Herbolzheim|48.219|7.777
79341|Kenzingen|48.196|7.770
79346|Endingen am Kaiserstuhl|48.133|7.700
79348|Freiamt|48.167|7.917
79350|Sexau|48.102|7.908
79353|Bahlingen am Kaiserstuhl|48.123|7.739
79356|Eichstetten am Kaiserstuhl|48.083|7.733
79359|Riegel am Kaiserstuhl|48.150|7.750
79361|Sasbach am Kaiserstuhl|48.133|7.617
79362|Forchheim|48.167|7.700
79364|Malterdingen|48.157|7.786
79365|Rheinhausen|48.227|7.711
79367|Weisweil|48.199|7.677
79369|Wyhl am Kaiserstuhl|48.167|7.650
79379|Müllheim|47.808|7.630
79395|Neuenburg am Rhein|47.814|7.560
79400|Kandern|47.714|7.662
79410|Badenweiler|47.802|7.672
79415|Bad Bellingen|47.731|7.558
79418|Schliengen|47.757|7.576
79423|Heitersheim|47.875|7.657
79424|Auggen|47.783|7.600
79426|Buggingen|47.847|7.638
79427|Eschbach|47.891|7.655
79429|Malsburg-Marzell|47.733|7.708
79513|Röttlerweiler|47.632|7.659
79533|Agentur für Arbeit Lörrach|47.615|7.667
79537|Karstadt Warenhaus GmbH|47.615|7.662
79539|Lörrach|47.618|7.659
79540|Lörrach|47.617|7.667
79541|Lörrach|47.633|7.692
79574|Vitra Services GmbH|47.599|7.604
79576|Weil am Rhein|47.593|7.621
79578|Steinen|47.650|7.733
79585|Steinen|47.650|7.733
79588|Efringen-Kirchen|47.650|7.567
79589|Binzen|47.633|7.617
79591|Eimeldingen|47.633|7.600
79592|Fischingen|47.650|7.600
79594|Inzlingen|47.589|7.691
79595|Rümmingen|47.641|7.642
79597|Schallbach|47.650|7.633
79599|Wittlingen|47.655|7.651
79618|Rheinfelden|47.572|7.784
79639|Grenzach-Wyhlen|47.550|7.683
79650|Schopfheim|47.651|7.821
79662|Novartis Pharma Produktion|47.620|7.905
79664|Wehr|47.630|7.904
79669|Zell im Wiesental|47.706|7.853
79674|Todtnau|47.829|7.944
79677|Schönau im Schwarzwald|47.786|7.887
79682|Todtmoos|47.740|8.002
79683|Bürchau|47.774|7.827
79685|Häg-Ehrsberg|47.742|7.908
79686|Hasel|47.653|7.897
79688|Hausen im Wiesental|47.683|7.850
79689|Maulburg|47.646|7.782
79691|Neuenweg|47.796|7.827
79692|Elbenschwand|47.737|7.796
79694|Utzenfeld|47.800|7.917
79695|Wieden|47.841|7.882
79697|Wies|47.748|7.768
79699|Wieslet|47.688|7.798
79713|Bad Säckingen|47.554|7.946
79725|Laufenburg|47.565|8.060
79730|Murg|47.555|8.022
79733|Görwihl|47.643|8.075
79736|Rickenbach|47.619|7.979
79737|Herrischried|47.667|8.000
79739|Schwörstadt|47.593|7.878
79749|AOK - Die Gesundheitskasse Bezirksdirektion Waldshut Tiengen|47.621|8.218
79761|Waldshut-Tiengen|47.623|8.217
79771|Klettgau|47.650|8.400
79774|Albbruck|47.591|8.130
79777|Ühlingen-Birkendorf|47.717|8.317
79780|Stühlingen|47.746|8.448
79787|Lauchringen|47.627|8.314
79790|Küssaberg|47.600|8.320
79793|Wutöschingen|47.660|8.367
79798|Jestetten|47.650|8.567
79801|Hohentengen am Hochrhein|47.570|8.432
79802|Dettighofen|47.623|8.485
79804|Dogern|47.609|8.167
79805|Eggingen|47.700|8.400
79807|Lottstetten|47.633|8.567
79809|Weilheim|47.667|8.233
79821|Sparkasse Hochschwarzwald|47.911|8.214
79822|Titisee-Neustadt|47.921|8.191
79837|Ibach|47.750|8.127
79843|Löffingen|47.884|8.344
79848|Bonndorf im Schwarzwald|47.819|8.341
79853|Lenzkirch|47.868|8.202
79856|Hinterzarten|47.903|8.107
79859|Schluchsee|47.817|8.183
79862|Höchenschwand|47.733|8.167
79865|Grafenhausen|47.775|8.257
79868|Feldberg|47.865|8.070
79871|Eisenbach (Hochschwarzwald)|47.967|8.267
79872|Bernau|47.800|8.038
79874|Breitnau|47.933|8.083
79875|Dachsberg|47.730|8.100
79877|Friedenweiler|47.918|8.256
79879|Wutach|47.833|8.433
80097|Amtsgericht München Strafabteilung|48.145|11.557
80200|Siemens AG|48.091|11.656
80217|Deutsche Post AG Direkt Marketing Center|48.144|11.549
80218|FNZ Bank AG|48.145|11.682
80219|Mirion Medical GmbH|48.145|11.485
80221|Hypo Real Estate Holding GmbH|48.143|11.572
80222|HUK-Coburg Versicherungsgruppe|48.138|11.550
80240|Nokia Solutions and Networks GmbH & Co. KG|48.115|11.597
80248|DeutschlandCard GmbH|48.133|11.620
80249|Computershare Deutschland|48.141|11.573
80250|Serviceplan Gruppe SE & Co. KG|48.128|11.609
80251|Check 24 Vergleichsportal Versicherungen AG|48.144|11.536
80258|GlaxoSmithKline Consumer Healthcare GmbH & Co. KG a Haleon company|48.140|11.528
80259|Allianz Bank|48.146|11.543
80260|Telefonica O2 Germany GmbH & Co. OHG|48.177|11.533
80263|Boesche Staatliche Lotterieeinnahme|48.160|11.575
80264|VHV Vereinigte Hannoversche Versicherung a.G.|48.175|11.529
80266|AOK Bayern - Die Gesundheitskasse Direktion München|48.141|11.530
80267|Berufsgenossenschaft der Bauwirtschaft Bezirksverwaltung München|48.150|11.551
80268|DZ BANK AG Deutsche Genossenschaftsbank|48.146|11.574
80269|Finanzamt München / Abt. II|48.145|11.544
80270|Berufsgenossenschaft Handel und Warenlogistik, Regionaldirektion Südost|48.153|11.514
80271|Deutsche Bank AG|48.138|11.557
80272|Münchener Hypothekenbank eG|48.141|11.584
80273|Commerzbank AG|48.140|11.573
80275|Finanzamt München / Abt.- Körperschaften|48.143|11.565
80276|Finanzamt München / Abt. I|48.143|11.567
80277|BayernLB Bayerische Landesbank|48.144|11.573
80278|UniCredit Bank AG|48.151|11.598
80279|KREISSPARKASSE MÜNCHEN STARNBERG EBERSBERG|48.133|11.567
80280|LBS Bayerische Landesbausparkasse|48.143|11.553
80281|Deutsche Bundesbank Hauptverwaltung München|48.146|11.579
80282|Münchener Zeitungs-Verlag GmbH & Co|48.139|11.556
80283|Münchener Verein|48.134|11.558
80285|Donner & Reuschel AG|48.088|11.643
80287|Stadtwerke München|48.172|11.532
80289|Süddeutscher Verlag GmbH|48.137|11.635
80290|Technische Universität München Präsidialbüro W. A. Herrmann|48.149|11.568
80291|Allianz Private Krankenversicherungs-AG|48.105|11.645
80292|WWK Lebensversicherung AG|48.145|11.552
80294|E.ON Bayern AG|48.149|11.522
80295|Schweitzer Fachinformationen oHG|48.138|11.522
80297|Deutsches Patent- und Markenamt|48.133|11.584
80298|Europäisches Patentamt|48.127|11.571
80300|Bayerischer Rundfunk|48.144|11.555
80301|Finanzamt München / Abt. III|48.145|11.543
80302|Finanzamt München / Abt. IV|48.146|11.546
80303|Finanzamt München / Abt. V|48.146|11.546
80304|Agentur für Arbeit München|48.126|11.559
80306|Deutsches Museum|48.131|11.586
80308|Debeka Versicherungen und Bausparkasse|48.137|11.569
80309|Erzbischöfliches Ordinariat München|48.139|11.569
80310|Betriebs-Center für Banken AG|48.115|11.597
80311|UniCredit Bank GmbH|48.150|11.617
80313|Stadtverwaltung|48.138|11.575
80314|Deutsche Postbank AG Niederlassung München|48.115|11.597
80315|Amtsgericht München|48.141|11.570
80316|Landgericht München I|48.140|11.565
80317|Deutsche Postbank AG Niederlassung München|48.115|11.597
80318|Deutsche Postbank AG Niederlassung München|48.135|11.565
80319|LKV Landeskuratorium für tierische Veredelung Bayern e. V.|48.145|11.485
80320|Landgericht München II|48.145|11.555
80322|Deutsche Post AG Niederlassung BRIEF München|48.149|11.524
80323|Allianz Lebensversicherungs AG|48.142|11.555
80324|Deutsche Post AG Zentrales Management Dialogpost|48.145|11.485
80325|Amtsgericht München|48.158|11.556
80326|MAGNUS GmbH|48.137|11.570
80327|Ludwig Beck am Rathauseck Textilhaus Feldmeier AG|48.141|11.574
80328|VdK Der Sozialverband Bayern e. V.|48.150|11.575
80329|SOS-Kinderdörfer|48.158|11.526
80331|München|48.135|11.571
80333|München|48.145|11.567
80335|München|48.143|11.555
80336|München|48.135|11.559
80337|München|48.122|11.545
80339|München|48.139|11.534
80340|Creditreform München Frühschulz und Wipperling KG|48.096|11.515
80466|Landeshauptstadt München Kreisverwaltungsreferat|48.124|11.552
80469|München|48.130|11.573
80524|Bayer. Staatsministerium des Innern|48.143|11.577
80525|Bayerisches Staatsministerium für Wirtschaft, Verkehr und Technologie|48.142|11.591
80530|Versicherungskammer Bayern|48.138|11.591
80534|Regierung von Oberbayern|48.139|11.586
80535|Bayerisches Staatsministerium der Finanzen und für Heimat|48.144|11.585
80538|München|48.140|11.588
80539|München|48.150|11.583
80632|Kreiswehrersatzamt|48.157|11.540
80634|München|48.149|11.533
80636|München|48.156|11.541
80637|München|48.172|11.528
80638|München|48.160|11.493
80639|München|48.153|11.515
80682|Kantar Deutschland GmbH|48.145|11.485
80684|Kreisverwaltungsreferat Umweltzone|48.133|11.521
80686|München|48.138|11.507
80687|München|48.141|11.502
80689|München|48.129|11.489
80700|GlaxoSmithKline GmbH & Co. KG|48.140|11.606
80786|Alphabet Fuhrparkmanagement GmbH|48.193|11.608
80787|BMW Bank GmbH|48.188|11.602
80788|Rolls-Royce Motor Cars|48.188|11.602
80789|DBV-Winterthur Versicherungen|48.175|11.586
80790|Allianz ONE-Business Solutions GmbH Hauptverwaltung|48.154|11.589
80791|Deutsche Post ZSP München 40|48.171|11.588
80792|Bay. Staatsministerium f. Arbeit u. Sozialordnung, Familie u. Frauen|48.159|11.560
80794|Oskar Schunck GmbH & Co. KG|48.154|11.584
80796|München|48.150|11.583
80797|München|48.161|11.559
80798|München|48.150|11.583
80799|München|48.150|11.583
80801|München|48.150|11.583
80802|München|48.166|11.590
80803|München|48.150|11.583
80804|München|48.174|11.586
80805|München|48.172|11.596
80807|München|48.183|11.576
80809|München|48.179|11.562
80920|OSRAM GmbH|48.182|11.597
80931|Bayr. Rundfunk Fernsehstudio Freimann|48.189|11.627
80933|München|48.222|11.548
80935|München|48.204|11.559
80937|München|48.197|11.572
80939|München|48.205|11.624
80991|Franz Xaver Meiller Fahrzeug- und Maschinenfabrik-GmbH & Co KG|48.177|11.524
80992|München|48.178|11.517
80993|München|48.182|11.533
80995|München|48.198|11.518
80997|München|48.183|11.478
80999|München|48.185|11.464
81236|Berufsgenossenschaft Holz und Metall Bezirksverwaltung|48.144|11.473
81237|Berufsgenossenschaft der Bauwirtschaft Bezirksverwaltung München (Tiefbau)|48.144|11.475
81238|AOK Bayern - Die Gesundheitskasse Geschäftsstelle Pasing|48.146|11.457
81241|München|48.148|11.463
81243|München|48.147|11.451
81245|München|48.162|11.414
81247|München|48.166|11.467
81248|München|48.162|11.414
81249|München|48.150|11.583
81340|CASHCONTROL Consulting GmbH|48.111|11.550
81350|ADAC Zuhause Versicherung AG|48.133|11.528
81355|ADAC Service GmbH Assistance Regulierung|48.133|11.528
81356|ADAC Versicherung AG Assistance Regulierung|48.133|11.528
81357|Continentale Lebensversicherung a.G.|48.096|11.533
81358|Continentale Krankenversicherung Kundendienst - Centrum|48.096|11.533
81359|ADAC e.V. Schadenregulierung|48.133|11.528
81360|ADAC e. V.|48.133|11.528
81362|ADAC Versicherung|48.133|11.528
81363|ADAC Autoversicherung AG|48.133|11.528
81364|ADAC Rechtsschutz Versicherung AG|48.133|11.528
81365|ADAC Versicherung AG|48.133|11.528
81366|Porr GmbH & Co. KGaA|48.107|11.526
81367|Philip Morris GmbH|48.123|11.453
81369|München|48.112|11.531
81371|München|48.117|11.548
81373|München|48.117|11.539
81375|München|48.119|11.492
81377|München|48.120|11.500
81379|München|48.099|11.520
81475|München|48.150|11.583
81476|München|48.084|11.492
81477|München|48.083|11.504
81479|München|48.092|11.539
81531|CASHCONTROL Consulting GmbH|48.111|11.550
81533|Zonzoo GmbH|48.104|11.600
81534|Beihilfe-Service Gesellschaft mbH|48.153|11.620
81535|Bayern-Versicherung|48.114|11.588
81536|AGA International S.A. Niederlassung für Deutschland|48.110|11.579
81537|Bayerische Beamtenkrankenkasse AG|48.138|11.590
81539|München|48.110|11.590
81541|München|48.116|11.579
81543|München|48.120|11.573
81545|München|48.083|11.562
81547|München|48.098|11.582
81549|München|48.109|11.607
81550|Versicherungskammer Bayern|48.138|11.591
81627|Bayerischer Landtag Fraktion Bündnis 90/Die Grünen|48.136|11.594
81655|Serviceplan Gruppe SE & Co. KG|48.128|11.609
81658|Medizinischer Dienst der Krankenversicherung Bayern|48.133|11.611
81660|Landeshauptstadt München Baureferat|48.131|11.612
81662|Techniker Krankenkasse Servicezentrum Beitrag|48.121|11.607
81663|Airbus Group|48.044|11.623
81664|Rohde & Schwarz GmbH & Co. KG|48.132|11.620
81665|Deutsche Telekom AG|48.132|11.614
81667|München|48.129|11.598
81669|München|48.123|11.604
81671|München|48.122|11.620
81673|München|48.127|11.632
81675|München|48.135|11.604
81677|München|48.138|11.615
81679|München|48.151|11.610
81713|Deutsche Rentenversicherung Knappschaft-Bahn-See Gesch.-St. München|48.097|11.646
81716|Dialog-Lebensversicherung AG|48.366|10.858
81718|Dialog Versicherung AG|48.105|11.639
81723|Generali Versicherung|48.138|11.569
81725|AMB Generali Schadenmanagement GmbH|48.105|11.642
81726|Infineon Technologies AG|48.081|11.616
81727|Allianz Private Krankenversicherungs-AG Niederlassung München|48.105|11.645
81728|D.A.S. Direktion|48.103|11.645
81729|Deutsche Rentenversicherung Bayern Süd|48.103|11.648
81731|Generali Versicherung AG|48.105|11.639
81732|BAYERISCHE BEAMTEN VERSICHERUNGEN|48.098|11.646
81733|ERGO Versicherung AG|48.103|11.645
81735|München|48.113|11.647
81737|München|48.110|11.618
81739|München|48.150|11.583
81823|Messe München GmbH|48.134|11.693
81825|München|48.118|11.661
81827|München|48.115|11.697
81829|München|48.140|11.680
81911|Swiss Re Europe S.A. Niederlassung Deutschland|48.187|11.652
81918|BayWa AG|48.153|11.617
81919|Bayerische Ärzteversorgung|48.149|11.622
81920|Zusatzversorgungskasse der bayerischen Gemeinden|48.149|11.622
81921|Bayer. Versorgungskammer|48.149|11.623
81925|München|48.164|11.622
81927|München|48.161|11.639
81929|München|48.141|11.637
81987|INA-NZ BZA|48.149|11.524
81988|Deutsche Post AG Rücksendezentrum München|48.149|11.524
81989|Deutsche Post AG Nachsendezentrum München|48.149|11.524
81995|Deutsche Post AG SB-Nachsende-/Lagerservice|48.149|11.524
81999|Deutsche Post AG Nachsendungsauftragszentrum|48.149|11.524
82008|Unterhaching|48.066|11.616
82024|Taufkirchen|48.049|11.617
82030|Wealthcap Kapitalverwaltungsgesellschaft mbH|48.067|11.548
82031|Grünwald|48.039|11.523
82032|Deisenhofen bei München|48.018|11.589
82038|Arval Deutschland GmbH|48.031|11.580
82039|Sigma|48.030|11.585
82041|Oberhaching|48.025|11.597
82047|Autovermietung Sixt|48.043|11.511
82049|Pullach im Isartal|48.061|11.521
82054|Sauerlach|47.959|11.567
82057|Icking|47.950|11.433
82061|Neuried|48.093|11.466
82064|Straßlach-Dingharting|48.005|11.514
82065|Baierbrunn|48.020|11.487
82067|Kloster Schäftlarn|47.989|11.443
82069|Schäftlarn|47.990|11.456
82110|Germering|48.134|11.377
82131|Gauting|48.069|11.377
82140|Olching|48.200|11.333
82152|Planegg|48.103|11.412
82166|Gräfelfing|48.119|11.429
82175|Amway GmbH|48.174|11.366
82178|Puchheim|48.150|11.350
82194|Gröbenzell|48.200|11.367
82205|Gilching|48.108|11.294
82211|Herrsching am Ammersee|47.999|11.177
82216|Maisach|48.217|11.267
82223|Eichenau|48.167|11.317
82229|Seefeld|48.035|11.214
82234|Weßling|48.075|11.248
82237|Wörthsee|48.072|11.202
82239|Alling|48.140|11.301
82254|ESG Elektroniksystem- und Logistik GmbH|48.166|11.222
82256|Fürstenfeldbruck|48.179|11.255
82266|Inning am Ammersee|48.076|11.152
82269|Geltendorf|48.117|11.032
82272|Moorenweis|48.156|11.079
82275|Emmering|48.183|11.283
82276|Adelshofen|48.183|11.117
82278|Althegnenberg|48.233|11.067
82279|Eching am Ammersee|48.083|11.117
82281|Egenhofen|48.283|11.167
82282|Pischertshofen|48.283|11.167
82284|Grafrath|48.117|11.167
82285|Hattenhofen|48.222|11.116
82287|Jesenwang|48.167|11.133
82288|Kottgeisering|48.117|11.133
82290|Landsberied|48.167|11.167
82291|Mammendorf|48.208|11.163
82293|Mittelstetten|48.250|11.100
82294|Oberschweinbach|48.238|11.156
82296|Schöngeising|48.141|11.204
82297|Steindorf|48.217|11.000
82299|Türkenfeld|48.105|11.083
82317|Sparkasse Starnberg|48.000|11.346
82319|Starnberg|48.002|11.344
82322|Deutsche Post AG Niederlassung BRIEF Starnberg|48.014|11.425
82327|Tutzing|47.909|11.280
82335|Berg|47.967|11.354
82340|Feldafing|47.946|11.293
82343|Pöcking|47.967|11.300
82346|Andechs|47.975|11.183
82347|Bernried|47.866|11.294
82349|Pentenried|48.100|11.400
82360|Xylem Analytics Germany GmbH|47.839|11.144
82362|Weilheim in Oberbayern|47.838|11.149
82363|Agentur für Arbeit Weilheim i. OB|47.834|11.146
82377|Penzberg|47.753|11.377
82380|Peißenberg|47.805|11.070
82383|Hohenpeißenberg|47.800|11.000
82386|Oberhausen|47.775|11.150
82387|Antdorf|47.751|11.309
82389|Böbing|47.756|10.989
82390|Eberfing|47.792|11.200
82392|Habach|47.733|11.283
82393|Iffeldorf|47.767|11.317
82395|Obersöchering|47.733|11.217
82396|Pähl|47.900|11.183
82398|Polling|47.811|11.132
82399|Raisting|47.917|11.100
82401|Rottenbuch|47.733|10.967
82402|Seeshaupt|47.825|11.302
82404|Sindelsdorf|47.725|11.333
82405|Wessobrunn|47.874|11.025
82407|Wielenbach|47.874|11.159
82409|Wildsteig|47.702|10.938
82418|Seehausen am Staffelsee|47.689|11.201
82431|Kochel am See|47.659|11.368
82432|Urfeld, Oberbayern|47.617|11.350
82433|Bad Kohlgrub|47.667|11.050
82435|Bad Bayersoien|47.683|11.000
82436|Eglfing|47.733|11.183
82438|Eschenlohe|47.600|11.183
82439|Großweil|47.676|11.301
82441|Ohlstadt|47.633|11.233
82442|Saulgrub|47.666|11.025
82444|Schlehdorf|47.658|11.315
82445|Schwaigen|47.617|11.150
82447|Spatzenhausen|47.717|11.200
82449|Uffing am Staffelsee|47.717|11.150
82467|Garmisch-Partenkirchen|47.492|11.096
82475|Schneefernerhaus|47.417|10.979
82481|Mittenwald|47.442|11.262
82487|Oberammergau|47.598|11.067
82488|Ettal|47.567|11.100
82490|Farchant|47.530|11.111
82491|Grainau|47.476|11.024
82493|Klais|47.500|11.283
82494|Krün|47.505|11.279
82496|Oberau|47.560|11.139
82497|Unterammergau|47.617|11.027
82499|Wallgau|47.517|11.283
82515|Wolfratshausen|47.913|11.422
82538|Geretsried|47.858|11.480
82541|Münsing|47.900|11.367
82544|Egling|47.923|11.505
82547|Eurasburg|47.854|11.406
82549|Königsdorf|47.816|11.481
83018|Agentur für Arbeit Rosenheim|47.855|12.114
83019|TM Börsenverlag AG|47.845|12.083
83022|Rosenheim|47.855|12.123
83024|Rosenheim|47.875|12.111
83026|Rosenheim|47.839|12.103
83034|Deutsche Post AG Niederlassung BRIEF Rosenheim|47.842|12.077
83043|Bad Aibling|47.864|12.011
83052|Bruckmühl|47.879|11.911
83059|Kolbermoor|47.850|12.067
83064|Raubling|47.791|12.111
83071|Stephanskirchen|47.854|12.186
83075|Bad Feilnbach|47.773|12.010
83080|Oberaudorf|47.648|12.172
83083|Riedering|47.839|12.208
83088|Kiefersfelden|47.614|12.191
83093|Bad Endorf|47.909|12.298
83098|Brannenburg|47.740|12.092
83101|Rohrdorf|47.797|12.170
83104|Tuntenhausen|47.935|12.015
83109|Großkarolinenfeld|47.891|12.081
83112|Frasdorf|47.804|12.285
83115|Neubeuern|47.774|12.140
83119|Obing|48.001|12.405
83122|Samerberg|47.776|12.191
83123|Amerang|47.991|12.308
83125|Eggstätt|47.927|12.379
83126|Flintsbach|47.726|12.124
83128|Halfing|47.952|12.275
83129|Höslwang|47.954|12.329
83131|Nußdorf am Inn|47.742|12.156
83132|Pittenhart|47.977|12.390
83134|Prutting|47.893|12.202
83135|Schechen|47.929|12.124
83137|Schonstett|47.983|12.250
83139|Söchtenau|47.931|12.230
83209|Prien am Chiemsee|47.856|12.346
83224|Grassau|47.782|12.468
83228|Taunus BKK Versichertenservice|47.766|12.324
83229|Aschau im Chiemgau|47.777|12.323
83233|Bernau am Chiemsee|47.812|12.376
83236|Übersee|47.817|12.483
83242|Reit im Winkl|47.659|12.528
83246|Unterwössen|47.733|12.467
83250|Marquartstein|47.759|12.462
83253|Rimsting|47.881|12.337
83254|Breitbrunn am Chiemsee|47.889|12.400
83256|Chiemsee|47.867|12.417
83257|Gstadt am Chiemsee|47.885|12.418
83259|Schleching|47.721|12.395
83274|Agentur für Arbeit Traunstein|47.867|12.623
83276|Finanzamt Traunstein|47.870|12.640
83278|Traunstein|47.868|12.643
83301|Traunreut|47.963|12.592
83308|Trostberg|48.017|12.535
83313|Siegsdorf|47.823|12.643
83317|Teisendorf|47.849|12.819
83324|Ruhpolding|47.767|12.650
83329|Wonneberg|47.925|12.725
83334|Inzell|47.763|12.752
83339|Chieming|47.893|12.540
83342|Tacherting|48.078|12.570
83344|Bergen|47.804|12.583
83346|Bergen|47.804|12.583
83349|Palling|48.002|12.637
83352|Altenmarkt an der Alz|48.003|12.537
83355|Grabenstätt|47.845|12.543
83358|Seeon-Seebruck|47.967|12.467
83359|Hallabruck|47.867|12.700
83361|Kienberg|48.035|12.463
83362|Surberg|47.867|12.700
83364|Graben bei Neukirchen am Teisenberg|47.844|12.734
83365|Nußdorf|47.906|12.596
83367|Petting|47.912|12.815
83368|Anning bei Sankt Georgen, Chiemgau|47.983|12.567
83370|Seeon-Seebruck|47.967|12.467
83371|Roitham bei Stein an der Traun|48.000|12.550
83373|Taching am See|47.959|12.729
83374|Niedling|47.943|12.631
83376|Castrum|47.943|12.505
83377|Vachendorf|47.843|12.606
83379|Wonneberg|47.917|12.717
83394|MVS Mail & Vertriebsservice Ges.m.b.H.|47.835|12.978
83395|Freilassing|47.841|12.981
83404|Ainring|47.813|12.941
83410|Laufen|47.936|12.929
83413|Fridolfing|47.998|12.826
83416|Saaldorf-Surheim|47.875|12.942
83417|Kirchanschöring|47.953|12.834
83435|Bad Reichenhall|47.730|12.878
83451|Piding|47.767|12.917
83454|Anger|47.802|12.858
83457|Bayerisch Gmain|47.717|12.900
83458|Schneizlreuth|47.683|12.800
83471|Berchtesgaden|47.616|12.994
83483|Bischofswiesen|47.631|12.983
83486|Ramsau|47.617|12.900
83487|Marktschellenberg|47.697|13.043
83489|Strub|47.625|12.974
83508|MEGGLE GmbH & Co. KG|48.057|12.186
83512|Wasserburg am Inn|48.053|12.223
83527|Kirchdorf|48.169|12.188
83530|Schnaitsee|48.067|12.367
83533|Edling|48.056|12.165
83536|Gars am Inn|48.150|12.283
83539|Pfaffing|48.086|12.113
83543|Rott am Inn|47.982|12.128
83544|Albaching|48.107|12.112
83546|Biburg, Gemeinde Gars am Inn|48.179|12.304
83547|Babensham|48.083|12.267
83549|Eiselfing|48.041|12.243
83550|Emmering|47.998|12.056
83552|Durrhausen|48.028|12.310
83553|Frauenneuharting|48.032|12.056
83555|Haiden bei Gars Bahnhof|48.150|12.283
83556|Griesstätt|47.994|12.177
83558|Maitenbeth|48.151|12.093
83559|Reiser, Gemeinde Gars am Inn|48.153|12.317
83561|Ramerberg|48.018|12.145
83562|Rechtmehring|48.117|12.167
83564|Soyen|48.108|12.210
83565|Ast, Gemeinde Frauenneuharting|48.016|12.016
83567|Unterreit|48.117|12.333
83569|Vogtareuth|47.947|12.181
83607|Holzkirchen|47.877|11.702
83620|Feldkirchen-Westerham|47.907|11.843
83623|Dietramszell|47.849|11.595
83624|Otterfing|47.909|11.675
83626|Valley|47.893|11.779
83627|Warngau|47.832|11.722
83629|Weyarn|47.858|11.799
83646|Bad Tölz|47.747|11.554
83661|Lenggries|47.683|11.567
83666|Waakirchen|47.773|11.673
83670|Bad Heilbrunn|47.747|11.459
83671|Benediktbeuern|47.706|11.415
83673|Bichl|47.720|11.412
83674|Gaißach|47.750|11.583
83676|Jachenau|47.606|11.434
83677|Reichersbeuern|47.767|11.625
83679|Sachsenkam|47.805|11.644
83684|Tegernsee|47.712|11.758
83700|Rottach-Egern|47.690|11.771
83703|Gmund am Tegernsee|47.751|11.738
83707|Bad Wiessee|47.717|11.717
83708|Kreuth|47.641|11.745
83714|Miesbach|47.789|11.834
83727|Schliersee|47.736|11.859
83730|Fischbachau|47.719|11.951
83734|Hausham|47.747|11.841
83735|Bayrischzell|47.674|12.014
83737|Irschenberg|47.833|11.917
83739|Hofreuth bei Wörnsmühl|47.833|11.917
84018|Agentur für Arbeit Landshut|48.544|12.144
84022|Deutsche Post AG Direkt Marketing Center|48.547|12.136
84023|Agentur für Arbeit Landshut|48.549|12.156
84024|Deutsche Rentenversicherung Bayern Süd Landshut|48.538|12.157
84026|Deutsche Telekom AG Niederlassung Landshut|48.539|12.157
84028|Landshut|48.536|12.152
84030|Ergolding|48.568|12.154
84032|Landshut|48.545|12.130
84034|Landshut|48.536|12.133
84036|Landshut|48.518|12.157
84048|Mainburg|48.642|11.781
84051|Essenbach|48.613|12.218
84056|Rottenburg an der Laaber|48.702|12.027
84061|Ergoldsbach|48.693|12.204
84066|Mallersdorf-Pfaffenberg|48.766|12.231
84069|Schierling|48.834|12.139
84072|Au in der Hallertau|48.558|11.741
84076|Pfeffenhausen|48.665|11.966
84079|Bruckberg|48.522|11.995
84082|Laberweinting|48.800|12.317
84085|Langquaid|48.823|12.051
84088|Neufahrn in Niederbayern|48.735|12.193
84089|Aiglsbach|48.692|11.708
84091|Attenhofen|48.651|11.848
84092|Bayerbach|48.705|12.297
84094|Elsendorf|48.708|11.810
84095|Furth|48.591|12.021
84097|Herrngiersdorf|48.789|12.072
84098|Hohenthann|48.658|12.031
84100|Niederaichbach|48.600|12.317
84101|Obersüßbach|48.617|11.950
84103|Postau|48.650|12.333
84104|Rudelzhausen|48.600|11.767
84106|Volkenschwand|48.600|11.883
84107|Weihmichl|48.600|12.050
84109|Wörth an der Isar|48.623|12.339
84130|Dingolfing|48.642|12.493
84137|Vilsbiburg|48.453|12.356
84140|Gangkofen|48.437|12.564
84144|Geisenhausen|48.476|12.258
84149|Velden|48.366|12.256
84152|Mengkofen|48.719|12.441
84155|Bodenkirchen|48.383|12.383
84160|Frontenhausen|48.546|12.531
84162|mhplus|48.553|12.554
84163|Marklkofen|48.550|12.567
84164|Moosthenning|48.677|12.497
84166|Adlkofen|48.550|12.267
84168|Aham|48.526|12.461
84169|Altfraunhofen|48.450|12.167
84171|Baierbach|48.417|12.200
84172|Buch am Erlbach|48.448|12.036
84174|Eching|48.500|12.067
84175|Schalkham|48.486|12.396
84177|Gottfrieding|48.637|12.536
84178|Kröning|48.533|12.367
84180|Loiching|48.617|12.433
84181|Neufraunhofen|48.400|12.217
84183|Niederviehbach|48.617|12.383
84184|Tiefenbach|48.500|12.100
84186|Vilsheim|48.449|12.107
84187|Weng|48.659|12.369
84189|Wurmsham|48.350|12.333
84307|Eggenfelden|48.405|12.758
84323|Massing|48.391|12.610
84326|Rimbach|48.464|12.690
84329|Wurmannsquick|48.353|12.786
84332|Hebertsfelden|48.406|12.823
84333|Malgersdorf|48.533|12.750
84335|Mitterskirchen|48.350|12.733
84337|Schönau|48.483|12.850
84339|Unterdietfurt|48.383|12.667
84347|Pfarrkirchen|48.432|12.938
84359|Simbach am Inn|48.266|13.023
84364|Bad Birnbach|48.445|13.091
84367|Tann|48.315|12.896
84371|Triftern|48.395|13.006
84375|Kirchdorf am Inn|48.248|12.985
84378|Dietersburg|48.492|12.925
84381|Johanniskirchen|48.533|12.950
84384|Wittibreut|48.329|12.987
84385|Egglham|48.529|13.054
84387|Julbach|48.254|12.958
84389|Postmünster|48.417|12.900
84405|Dorfen|48.270|12.161
84416|Inning am Holz|48.342|12.136
84419|Obertaufkirchen|48.266|12.269
84424|Isen|48.212|12.057
84427|Sankt Wolfgang|48.217|12.133
84428|Buchbach|48.312|12.273
84431|Rattenkirchen|48.246|12.341
84432|Hohenpolding|48.383|12.133
84434|Kirchberg|48.400|12.050
84435|Lengdorf|48.257|12.050
84437|Reichertsheim|48.200|12.283
84439|Steinkirchen|48.383|12.083
84453|Mühldorf am Inn|48.250|12.521
84478|Waldkraiburg|48.209|12.399
84489|Burghausen|48.169|12.831
84494|Niedertaufkirchen|48.325|12.504
84503|Altötting|48.225|12.677
84508|Burgkirchen an der Alz|48.167|12.732
84513|Töging am Inn|48.272|12.584
84518|Garching an der Alz|48.135|12.582
84524|Neuötting|48.241|12.690
84529|Tittmoning|48.062|12.768
84533|Stammham|48.250|12.883
84539|Ampfing|48.264|12.419
84543|Winhöring|48.267|12.650
84544|Aschau am Inn|48.199|12.350
84546|Egglkofen|48.400|12.450
84547|Emmerting|48.200|12.767
84549|Engelsberg|48.116|12.543
84550|Feichten an der Alz|48.083|12.600
84552|Geratskirchen|48.339|12.662
84553|Halsbach, Kreis Altötting|48.133|12.683
84555|Jettenbach|48.167|12.383
84556|Kastl|48.200|12.700
84558|Halsbach|48.086|12.667
84559|Kraiburg am Inn|48.182|12.431
84561|Mehring|48.183|12.783
84562|Mettenheim|48.267|12.467
84564|Oberbergkirchen|48.300|12.383
84565|Oberneukirchen|48.183|12.517
84567|Erlbach|48.283|12.775
84568|Pleiskirchen|48.307|12.598
84570|Polling|48.217|12.567
84571|Reischach|48.291|12.726
84573|Schönberg|48.333|12.433
84574|Taufkirchen|48.150|12.450
84576|Teising|48.227|12.611
84577|Tüßling|48.212|12.600
84579|Unterneukirchen|48.167|12.617
85037|Agentur für Arbeit Ingolstadt|48.769|11.431
85046|Deutsche Post AG NL FILIALEN Ingolstadt|48.747|11.436
85047|Stadt Ingolstadt|48.763|11.426
85049|Ingolstadt|48.767|11.415
85051|Ingolstadt|48.721|11.410
85053|Ingolstadt|48.752|11.459
85055|Ingolstadt|48.776|11.446
85057|Ingolstadt|48.775|11.391
85071|Universitätsbibliothek|48.891|11.185
85072|Eichstätt|48.889|11.197
85077|Manching|48.717|11.494
85080|Gaimersheim|48.807|11.368
85084|Reichertshofen|48.658|11.466
85088|Vohburg an der Donau|48.770|11.618
85092|Kösching|48.814|11.505
85095|Denkendorf|48.928|11.457
85098|Großmehring|48.767|11.533
85101|Lenting|48.810|11.459
85104|Pförring|48.808|11.690
85107|Baar-Ebenhausen|48.671|11.470
85110|Kipfenberg|48.953|11.398
85111|Adelschlag|48.840|11.219
85113|Böhmfeld|48.861|11.368
85114|Buxheim|48.807|11.292
85116|Egweil|48.783|11.233
85117|Eitensheim|48.817|11.317
85119|Ernsgaden|48.733|11.583
85120|Hepberg|48.822|11.462
85122|Hitzhofen|48.850|11.317
85123|Karlskron|48.683|11.417
85125|Kinding|49.002|11.383
85126|Münchsmünster|48.767|11.683
85128|Nassenfels|48.800|11.226
85129|Oberdolling|48.829|11.593
85131|Pollenfeld|48.950|11.200
85132|Schernfeld|48.900|11.100
85134|Stammham|48.856|11.455
85135|Titting|48.997|11.211
85137|Walting|48.917|11.300
85139|Wettstetten|48.822|11.414
85217|BKK ProVita|48.238|11.350
85219|Finanzamt Dachau|48.261|11.440
85221|Dachau|48.260|11.434
85229|Markt Indersdorf|48.361|11.378
85232|Bergkirchen|48.257|11.365
85235|Pfaffenhofen an der Glonn|48.302|11.181
85238|Petershausen|48.410|11.471
85241|Hebertshausen|48.290|11.465
85244|Röhrmoos|48.330|11.447
85247|Schwabhausen|48.303|11.356
85250|Altomünster|48.388|11.257
85253|Erdweg|48.332|11.303
85254|Sulzemoos|48.291|11.264
85256|Vierkirchen|48.367|11.467
85258|Weichs|48.383|11.417
85259|Wiedenzhausen|48.300|11.239
85273|Hipp GmbH & Co Vertrieb KG|48.526|11.508
85276|Pfaffenhofen an der Ilm|48.515|11.503
85283|Wolnzach|48.604|11.626
85290|Geisenfeld|48.684|11.612
85293|Reichertshausen|48.467|11.517
85296|Rohrbach|48.617|11.567
85298|Scheyern|48.500|11.467
85301|Schweitenkirchen|48.503|11.604
85302|Gerolsbach|48.493|11.361
85304|Ilmmünster|48.483|11.500
85305|Jetzendorf|48.433|11.417
85307|Paunzhausen|48.475|11.565
85309|Pörnbach|48.617|11.467
85322|Agentur für Arbeit Freising|48.399|11.752
85350|Stadtverwaltung Freising|48.396|11.740
85354|Freising|48.394|11.733
85356|Freising|48.392|11.757
85359|Deutsche Post AG Niederlassung BRIEF Freising|48.355|11.742
85366|Sparkasse Freising Moosburg|48.468|11.942
85368|Moosburg|48.483|11.937
85374|Office Discount|48.312|11.649
85375|Neufahrn bei Freising|48.316|11.663
85376|Hetzenhausen|48.317|11.667
85385|IKEA Deutschland Verkaufs GmbH & Co KG Niederlassung Eching|48.306|11.632
85386|Eching|48.300|11.617
85391|Allershausen|48.433|11.600
85395|Attenkirchen|48.492|11.735
85399|Hallbergmoos|48.328|11.751
85402|Kranzberg|48.406|11.613
85405|Nandlstadt|48.536|11.807
85406|Zolling|48.450|11.767
85408|Gammelsdorf|48.550|11.950
85410|Haag an der Amper|48.458|11.828
85411|Hohenkammer|48.424|11.525
85413|Hörgertshausen|48.550|11.867
85414|Kirchdorf an der Amper|48.467|11.650
85416|Langenbach|48.433|11.850
85417|Marzling|48.409|11.794
85419|Mauern|48.517|11.900
85435|Erding|48.306|11.907
85445|Oberding|48.317|11.850
85447|Fraunberg|48.367|12.000
85452|Moosinning|48.277|11.845
85456|Wartenberg|48.406|11.989
85457|Wörth|48.245|11.902
85459|Berglern|48.384|11.930
85461|Bockhorn|48.315|11.987
85462|Eitting|48.360|11.891
85464|Finsing|48.216|11.824
85465|Langenpreising|48.426|11.972
85467|Neuching|48.233|11.850
85469|Walpertskirchen|48.258|11.975
85521|Ottobrunn|48.065|11.663
85540|Haar|48.109|11.726
85551|Kirchheim bei München|48.177|11.756
85560|Ebersberg|48.077|11.971
85567|Grafing bei München|48.034|11.938
85570|Markt Schwaben|48.203|11.876
85577|Universität der Bundeswehr München|48.080|11.638
85579|Neubiberg|48.077|11.658
85586|Poing|48.170|11.819
85591|Vaterstetten|48.105|11.768
85598|Baldham|48.115|11.796
85599|Parsdorf|48.142|11.788
85604|Zorneding|48.084|11.825
85608|Allianz Global Assistance International S.A. Deutschland|48.146|11.681
85609|Aschheim|48.171|11.717
85614|Kirchseeon|48.071|11.889
85617|Aßling|47.993|12.006
85622|Feldkirchen|48.148|11.731
85625|Glonn|47.969|11.884
85630|Grasbrunn|48.079|11.744
85635|Höhenkirchen-Siegertsbrunn|48.019|11.719
85639|W.L. Gore & Associates GmbH|48.075|11.723
85640|Putzbrunn|48.076|11.716
85643|Steinhöring|48.087|12.031
85646|Anzing|48.152|11.853
85649|Brunnthal|48.007|11.684
85652|Pliening|48.196|11.801
85653|Aying|47.970|11.777
85655|Loibersdorf bei Großhelfendorf|47.960|11.837
85656|Buch am Buchrain|48.215|11.995
85658|Egmating|48.004|11.795
85659|Forstern|48.183|11.977
85661|Forstinning|48.169|11.912
85662|Hohenbrunn|48.048|11.702
85664|Hohenlinden|48.156|11.995
85665|Moosach|48.032|11.875
85667|Oberpframmern|48.022|11.813
85669|Pastetten|48.199|11.944
85711|Danfoss Bauer GmbH|48.279|11.583
85716|Unterschleißheim|48.280|11.577
85736|HxGN Safety & Infrastructure GmbH|48.234|11.678
85737|Ismaning|48.233|11.683
85746|Swiss Life AG Niederlassung für Deutschland|48.250|11.629
85747|OSRAM GmbH|48.253|11.638
85748|Garching bei München|48.249|11.651
85757|Karlsfeld|48.217|11.467
85761|Helmholtz Zentrum München|48.221|11.589
85762|Bundesamt für Strahlenschutz Institut für Strahlenhygiene|48.235|11.569
85764|Oberschleißheim|48.250|11.567
85769|Allianz Versicherungs-AG Dienstleistungsgebiet Südost|48.188|11.646
85770|AllSecur Deutschland AG|48.188|11.646
85773|Kabelfernsehen München ServiCenter GmbH|48.191|11.651
85774|Unterföhring|48.193|11.643
85777|Fahrenzhausen|48.353|11.555
85778|Haimhausen|48.316|11.555
85821|Techniker Krankenkasse|48.332|11.741
86121|HUK-Coburg|48.365|10.890
86130|Dialog Lebensversicherungs AG|48.364|10.888
86131|Weltbild GmbH & Co. KG|48.347|10.884
86132|Berufsgenossenschaft Energie Textil Elektro Medienerzeugnisse|48.373|10.909
86133|Presse-Druck- und Verlags-GmbH|48.396|10.920
86134|AOK Bayern - Die Gesundheitskasse Direktion Augsburg|48.368|10.890
86135|BÖWE Textile Cleaning GmbH|48.367|10.893
86136|Deutsche Bundesbank Filiale Augsburg|48.365|10.895
86140|Haus St. Ulrich Tagungs- u.Seelsorge- zentrum der Diözese Augsburg KdöR|48.361|10.900
86141|Diözese Augsburg K.d.ö.R|48.374|10.896
86142|Amtsgericht Augsburg|48.369|10.892
86143|Stadt Augsburg|48.368|10.898
86144|Finanzamt Augsburg-Land|48.368|10.885
86145|Regierung von Schwaben|48.372|10.894
86147|California Kleindienst Autowaschtechnik GmbH|48.371|10.895
86150|Augsburg|48.367|10.892
86152|Augsburg|48.372|10.893
86153|Augsburg|48.366|10.903
86154|Augsburg|48.393|10.881
86156|Augsburg|48.382|10.855
86157|Augsburg|48.364|10.876
86159|Augsburg|48.351|10.895
86161|Augsburg|48.350|10.913
86163|Augsburg|48.355|10.943
86165|Augsburg|48.382|10.934
86167|Augsburg|48.388|10.916
86169|Augsburg|48.405|10.906
86177|Bayerisches Landesamt für Umwelt|48.327|10.903
86179|Augsburg|48.311|10.900
86197|Staatsanwaltschaft Augsburg|48.350|10.879
86199|Augsburg|48.329|10.858
86216|Handwerkskammer für Schwaben|48.349|10.917
86218|Agentur für Arbeit Augsburg|48.377|10.886
86219|manroland AG|48.382|10.888
86220|Deutsche Post AG GB Vertrieb GWK Direkt Marketing Center|48.339|10.884
86221|Sonepar Deutschland Region Süd GmbH|48.395|10.879
86222|UniCredit Bank AG|48.366|10.892
86223|Deutsche Rentenversicherung Schwaben|48.387|10.883
86225|Deutsche Post AG Niederlassung Betrieb Augsburg|48.412|10.866
86226|BARMER|48.363|10.895
86313|Provinzialat der Pallottiner|48.354|10.983
86316|Friedberg|48.357|10.985
86343|Königsbrunn|48.275|10.892
86356|Neusäß|48.392|10.833
86368|Gersthofen|48.424|10.873
86379|Amt für Ländliche Entwicklung Schwaben|48.244|10.359
86381|Krumbach|48.242|10.363
86391|Stadtbergen|48.366|10.846
86397|Trevira GmbH & Co KG|48.264|10.819
86399|Bobingen|48.271|10.834
86405|Meitingen|48.546|10.852
86415|Mering|48.266|10.985
86420|Diedorf|48.353|10.782
86424|Dinkelscherben|48.348|10.589
86436|WEKA Verlagsservice GmbH|48.294|10.964
86438|Kissing|48.304|10.971
86441|Zusmarshausen|48.400|10.599
86444|Affing|48.467|10.983
86447|Todtenweis|48.515|10.941
86450|Altenmünster|48.465|10.591
86453|Dasing|48.385|11.047
86456|Gablingen|48.450|10.817
86459|Gessertshausen|48.329|10.733
86462|Langweid am Lech|48.483|10.850
86465|Heretsried|48.457|10.698
86469|E. Raiss GmbH & Co. KG|48.290|10.456
86470|Thannhausen|48.283|10.469
86473|Ziemetshausen|48.292|10.535
86476|Neuburg an der Kammel|48.303|10.361
86477|Adelsried|48.425|10.718
86479|Aichen|48.229|10.540
86480|Waltenhausen|48.195|10.377
86482|Aystetten|48.406|10.777
86483|Balzhausen|48.242|10.494
86485|Biberbach|48.518|10.811
86486|Bonstetten|48.440|10.705
86488|Breitenthal|48.238|10.300
86489|Deisenhausen|48.255|10.327
86491|Ebershausen|48.206|10.316
86492|Egling an der Paar|48.183|10.983
86494|Emersacker|48.490|10.674
86495|Eurasburg|48.333|11.083
86497|Horgau|48.395|10.683
86498|Kettershausen|48.183|10.267
86500|Kutzenhausen|48.342|10.695
86502|Laugna|48.533|10.700
86504|Merching|48.246|10.985
86505|Münsterhausen|48.310|10.455
86507|Oberottmarshausen|48.228|10.863
86508|Rehling|48.483|10.933
86510|Ried|48.290|11.044
86511|Schmiechen|48.217|10.967
86513|Ursberg|48.264|10.446
86514|Ustersbach|48.317|10.650
86517|Wehringen|48.250|10.800
86519|Wiesenbach|48.267|10.333
86529|Schrobenhausen|48.561|11.261
86551|Aichach|48.458|11.134
86554|Pöttmes|48.584|11.088
86556|Kühbach|48.491|11.187
86558|Hohenwart|48.593|11.383
86559|Adelzhausen|48.357|11.139
86561|Aresing|48.533|11.300
86562|Berg im Gau|48.633|11.250
86564|Brunnen|48.629|11.309
86565|Gachenbach|48.500|11.233
86567|Hilgertshausen-Tandern|48.430|11.354
86568|Hollenbach|48.483|11.067
86570|Inchenhofen|48.513|11.115
86571|Langenmosen|48.607|11.214
86573|Obergriesbach|48.423|11.069
86574|Petersdorf|48.517|11.033
86576|Schiltberg|48.463|11.249
86577|Sielenbach|48.400|11.167
86579|Waidhofen|48.577|11.335
86606|Agentur für Arbeit Donauwörth|48.715|10.789
86607|AOK Bayern - Die Gesundheitskasse Direktion Donauwörth|48.717|10.777
86609|Donauwörth|48.718|10.779
86633|Neuburg an der Donau|48.732|11.187
86637|Wertingen|48.563|10.681
86640|Dehner Holding GmbH & Co. KG|48.690|10.914
86641|Rain|48.690|10.916
86643|Rennertshofen|48.759|11.045
86646|Erwin Müller|48.605|10.728
86647|Buttenwiesen|48.600|10.717
86650|Wemding|48.875|10.725
86652|Hama GmbH & Co. KG|48.847|10.859
86653|Monheim|48.818|10.881
86655|Harburg|48.787|10.689
86657|Bissingen|48.717|10.618
86660|Tapfheim|48.673|10.684
86663|Asbach-Bäumenheim|48.683|10.817
86666|Burgheim|48.700|11.016
86668|Karlshuld|48.682|11.285
86669|Königsmoos|48.667|11.217
86672|Thierhaupten|48.565|10.909
86673|Bergheim|48.761|11.257
86674|Baar|48.583|10.967
86675|Buchdorf|48.783|10.833
86676|Ehekirchen|48.633|11.100
86678|Ehingen|48.600|10.800
86679|Ellgau|48.600|10.867
86681|Fünfstetten|48.832|10.765
86682|Genderkingen|48.700|10.883
86684|Holzheim|48.611|10.948
86685|Huisheim|48.825|10.703
86687|Kaisheim|48.767|10.796
86688|Marxheim|48.742|10.945
86690|Mertingen|48.657|10.806
86692|Münster|48.623|10.902
86694|Niederschönenfeld|48.717|10.933
86695|Nordendorf|48.604|10.821
86697|Oberhausen|48.722|11.111
86698|Oberndorf am Lech|48.667|10.867
86700|Otting|48.873|10.800
86701|Rohrenfels|48.687|11.156
86703|Rögling|48.850|10.950
86704|Tagmersheim|48.817|10.967
86706|Weichering|48.717|11.321
86707|Westendorf|48.569|10.829
86709|Wolferstadt|48.904|10.781
86720|Nördlingen|48.851|10.489
86732|Oettingen in Bayern|48.953|10.605
86733|Alerheim|48.850|10.617
86735|Forheim|48.746|10.468
86736|Auhausen|49.008|10.622
86738|Deiningen|48.867|10.567
86739|Ederheim|48.808|10.466
86741|Ehingen am Ries|48.964|10.554
86742|Fremdingen|48.972|10.457
86744|Hainsfarth|48.958|10.625
86745|Hohenaltheim|48.784|10.535
86747|Maihingen|48.928|10.499
86748|Marktoffingen|48.926|10.471
86750|Megesheim|48.933|10.650
86751|Mönchsdeggingen|48.776|10.580
86753|Möttingen|48.809|10.590
86754|Munningen|48.917|10.600
86756|Reimlingen|48.817|10.517
86757|Wallerstein|48.887|10.476
86759|Wechingen|48.892|10.613
86807|Buchloe|48.037|10.726
86825|Bad Wörishofen|48.007|10.597
86830|Schwabmünchen|48.179|10.757
86833|Ettringen|48.100|10.650
86836|Obermeitingen|48.158|10.815
86842|Türkheim|48.064|10.642
86845|Großaitingen|48.227|10.780
86850|Fischach|48.291|10.656
86853|Langerringen|48.146|10.759
86854|Amberg|48.067|10.683
86856|Hiltenfingen|48.161|10.717
86857|Hurlach|48.118|10.811
86859|Igling|48.067|10.800
86860|Jengen|47.999|10.726
86862|Lamerdingen|48.092|10.740
86863|Langenneufnach|48.267|10.600
86865|Markt Wald|48.137|10.582
86866|Mickhausen|48.242|10.640
86868|Mittelneufnach|48.176|10.598
86869|Oberostendorf|47.944|10.743
86871|Rammingen|48.067|10.583
86872|Scherstetten|48.180|10.640
86874|Tussenhausen|48.102|10.561
86875|Waal|47.997|10.778
86877|Walkertshofen|48.226|10.588
86879|Wiedergeltingen|48.039|10.674
86894|Verlag Moderne Industrie|48.066|10.859
86895|Rhenus Medien Logistik GmbH & Co.KG|48.066|10.859
86896|Amtsgericht|48.050|10.872
86899|Landsberg am Lech|48.048|10.883
86911|Dießen am Ammersee|47.951|11.103
86915|Hilti|48.085|10.860
86916|Kaufering|48.091|10.879
86919|Utting am Ammersee|48.026|11.086
86920|Denklingen|47.917|10.850
86922|Eresing|48.087|11.024
86923|Finning|48.022|11.011
86925|Fuchstal|47.933|10.817
86926|Greifenberg|48.071|11.084
86928|Hofstetten|48.008|10.971
86929|Penzing|48.075|10.927
86931|Prittriching|48.201|10.928
86932|Pürgen|48.025|10.922
86934|Reichling|47.923|10.928
86935|Rott|47.905|10.973
86937|Scheuring|48.168|10.896
86938|Schondorf am Ammersee|48.053|11.091
86940|Schwifting|48.046|10.928
86941|Sankt Ottilien|48.096|11.045
86943|Thaining|47.973|10.958
86944|Unterdießen|47.983|10.833
86946|Vilgertshofen|47.950|10.917
86947|Weil|48.117|10.922
86949|Windach|48.067|11.033
86956|Schongau|47.812|10.897
86971|Peiting|47.795|10.930
86972|Altenstadt|47.824|10.875
86974|Apfeldorf|47.900|10.933
86975|Bernbeuren|47.737|10.777
86977|Burggen|47.777|10.817
86978|Hohenfurch|47.850|10.900
86980|Ingenried|47.817|10.783
86981|Kinsau|47.883|10.917
86983|Lechbruck|47.702|10.795
86984|Prem|47.683|10.800
86986|Schwabbruck|47.825|10.836
86987|Schwabsoien|47.833|10.833
86989|Steingaden|47.700|10.867
87428|Agentur für Arbeit Kempten|47.732|10.316
87432|Agentur für Arbeit Kempten|47.729|10.315
87435|Kempten|47.718|10.313
87437|Kempten|47.723|10.329
87439|Kempten|47.718|10.299
87443|Deutsche Post AG Kempten (Allgäu)|47.760|10.323
87448|Waltenhofen|47.673|10.307
87452|Altusried|47.804|10.214
87459|Pfronten|47.582|10.550
87463|Dietmannsried|47.808|10.290
87466|Oy-Mittelberg|47.633|10.433
87471|Durach|47.694|10.345
87474|Buchenberg|47.696|10.239
87477|Sulzberg|47.660|10.350
87480|Weitnau|47.642|10.127
87484|Nesselwang|47.623|10.502
87487|Wiggensbach|47.748|10.230
87488|Betzigau|47.733|10.383
87490|Haldenwang|47.800|10.350
87491|Jungholz|47.574|10.447
87493|Lauben|47.783|10.300
87494|Rückholz|47.667|10.550
87496|Untrasried|47.833|10.383
87497|Wertach|47.603|10.410
87499|Wildpoldsried|47.767|10.400
87509|Immenstadt im Allgäu|47.560|10.214
87527|Ofterschwang|47.509|10.258
87534|Oberstaufen|47.556|10.022
87538|Obermaiselstein|47.464|10.233
87541|Bad Hindelang|47.506|10.372
87544|Blaichach|47.542|10.258
87545|Burgberg im Allgäu|47.535|10.285
87547|Missen-Wilhams|47.600|10.117
87549|Rettenberg|47.574|10.292
87561|Oberstdorf|47.407|10.279
87600|Kaufbeuren|47.882|10.622
87616|Marktoberdorf|47.751|10.588
87629|Füssen|47.571|10.702
87634|Günzach|47.835|10.427
87637|Eisenberg|47.632|10.604
87640|Biessenhofen|47.831|10.640
87642|Halblech|47.632|10.820
87645|Schwangau|47.560|10.772
87647|Unterthingau|47.775|10.488
87648|Aitrang|47.817|10.533
87650|Baisweil|47.944|10.540
87651|Bidingen|47.830|10.726
87653|Eggenthal|47.917|10.517
87654|Friesenried|47.875|10.535
87656|Germaringen|47.923|10.672
87657|Görisried|47.707|10.510
87659|Hopferau|47.617|10.633
87660|Irsee|47.908|10.572
87662|Osterzell|47.892|10.750
87663|Lengenwang|47.700|10.600
87665|Mauerstetten|47.894|10.671
87666|Pforzen|47.930|10.614
87668|Rieden|47.950|10.650
87669|Rieden am Forggensee|47.617|10.717
87671|Ronsberg|47.896|10.416
87672|Roßhaupten|47.650|10.717
87674|Ruderatshofen|47.817|10.583
87675|Rettenbach am Auerberg|47.756|10.719
87677|Stöttwang|47.883|10.717
87679|Westendorf|47.933|10.717
87697|GEFRO GmbH & Co. KG|48.004|10.177
87700|Memmingen|47.984|10.185
87719|Mindelheim|48.046|10.492
87724|Ottobeuren|47.941|10.300
87727|Babenhausen|48.145|10.253
87730|Bad Grönenbach|47.877|10.222
87733|Markt Rettenbach|47.947|10.396
87734|Benningen|47.967|10.217
87736|Böhen|47.883|10.300
87737|Boos|48.075|10.195
87739|Breitenbrunn|48.133|10.400
87740|Buxheim|48.000|10.133
87742|Dirlewang|48.009|10.502
87743|Egg an der Günz|48.087|10.285
87745|Eppishausen|48.167|10.517
87746|Erkheim|48.037|10.336
87748|Fellheim|48.073|10.152
87749|Hawangen|47.967|10.267
87751|Heimertingen|48.033|10.150
87752|Holzgünz|48.025|10.259
87754|Kammlach|48.050|10.417
87755|Kirchhaslach|48.150|10.310
87757|Kirchheim in Schwaben|48.187|10.466
87758|Kronburg|47.904|10.157
87760|Lachen|47.946|10.239
87761|Lauben|48.059|10.290
87763|Lautrach|47.898|10.118
87764|Legau|47.856|10.130
87766|Memmingerberg|47.988|10.223
87767|Niederrieden|48.058|10.183
87769|Oberrieden|48.089|10.426
87770|Oberschönegg|48.108|10.299
87772|Pfaffenhausen|48.119|10.455
87773|Pleß|48.100|10.150
87775|Salgen|48.131|10.479
87776|Sontheim|48.007|10.355
87778|Stetten|48.024|10.445
87779|Trunkelsberg|48.000|10.217
87781|Ungerhausen|48.006|10.267
87782|Unteregg|47.967|10.467
87784|Westerheim|48.017|10.300
87785|Winterrieden|48.121|10.226
87787|Wolfertschwenden|47.894|10.267
87789|Woringen|47.917|10.200
88038|ZF Friedrichshafen AG|47.661|9.492
88039|Dornier GmbH|47.671|9.389
88040|Rolls-Royce Solutions GmbH|47.657|9.472
88041|Architekturbüro Wund|47.659|9.476
88045|Friedrichshafen|47.654|9.473
88046|Friedrichshafen|47.658|9.485
88048|Friedrichshafen|47.673|9.430
88069|Tettnang|47.669|9.591
88074|Meckenbeuren|47.700|9.567
88079|Kressbronn am Bodensee|47.598|9.597
88085|Langenargen|47.599|9.542
88086|Immenstaad am Bodensee|47.665|9.359
88090|Immenstaad am Bodensee|47.665|9.359
88094|Oberteuringen|47.724|9.470
88097|Eriskirch|47.625|9.542
88099|Neukirch|47.657|9.703
88129|AOK Bayern - Die Gesundheitskasse Direktion Lindau|47.547|9.700
88131|Lindau (Bodensee)|47.558|9.688
88138|Weißensberg|47.583|9.767
88142|Wasserburg (Bodensee)|47.567|9.633
88145|Opfenbach|47.642|9.833
88147|Achberg|47.633|9.717
88149|Nonnenhorn|47.574|9.610
88161|Lindenberg im Allgäu|47.603|9.886
88167|Stiefenhofen|47.629|10.004
88171|Weiler-Simmerberg|47.583|9.914
88175|Scheidegg|47.581|9.848
88178|Heimenkirch|47.630|9.903
88179|Oberreute|47.563|9.944
88209|Deutsche Telekom AG NL Ravensburg|47.787|9.618
88212|Ravensburg|47.782|9.618
88213|Ravensburg|47.772|9.557
88214|Ravensburg|47.781|9.612
88225|Deutsche Post AG Niederlassung BRIEF Ravensburg|47.820|9.637
88226|Deutsche Post AG Direkt Marketing Center|47.781|9.605
88237|Stadtverwaltung|47.689|9.829
88239|Wangen im Allgäu|47.690|9.832
88248|Industrie- u. Handelskammer Bodensee-Oberschwaben|47.799|9.623
88250|Weingarten|47.810|9.639
88255|Baindt|47.839|9.659
88260|Argenbühl|47.667|9.933
88263|Horgenzell|47.800|9.500
88267|Vogt|47.767|9.767
88271|Wilhelmsdorf|47.866|9.426
88273|Fronreute|47.867|9.583
88276|Berg|47.817|9.600
88279|Amtzell|47.700|9.750
88281|Schlier|47.770|9.674
88284|Wolpertswende|47.895|9.612
88285|Bodnegg|47.710|9.688
88287|Grünkraut|47.744|9.656
88289|Waldburg|47.757|9.713
88297|Bürgermeisteramt|47.830|10.022
88299|Leutkirch im Allgäu|47.827|10.021
88315|Argentalklinik I Fachklinik für konser- vative Orthopädie und Rheumatologie|47.697|10.037
88316|Isny im Allgäu|47.693|10.039
88317|Aichstetten|47.893|10.078
88319|Aitrach|47.933|10.083
88326|Aulendorf|47.951|9.637
88336|Versandhaus Walz GmbH|47.931|9.759
88339|Bad Waldsee|47.920|9.755
88348|Allmannsweiler|48.020|9.549
88353|Kißlegg|47.789|9.884
88356|Ostrach|47.950|9.383
88361|Boms|47.933|9.516
88364|Wolfegg|47.820|9.795
88367|Hohentengen|48.029|9.377
88368|Bergatreute|47.850|9.750
88370|Ebenweiler|47.900|9.517
88371|Ebersbach-Musbach|47.967|9.583
88373|Fleischwangen|47.883|9.483
88374|Hoßkirch|47.950|9.450
88376|Königseggwald|47.933|9.417
88377|Riedhausen|47.909|9.428
88379|Guggenhausen|47.900|9.458
88396|Stadtverwaltung|48.100|9.793
88397|Boehringer Ingelheim Pharma GmbH & Co.KG|48.111|9.798
88400|Biberach an der Riß|48.097|9.802
88410|Bad Wurzach|47.908|9.897
88416|Ochsenhausen|48.065|9.967
88422|Tiefenbach|48.083|9.612
88427|Bad Schussenried|48.012|9.670
88430|Rot an der Rot|48.013|10.030
88433|Schemmerhofen|48.170|9.794
88436|Eberhardzell Füramoos|48.000|9.893
88437|Maselheim|48.133|9.883
88441|Mittelbiberach|48.083|9.750
88444|Ummendorf|48.067|9.833
88447|Warthausen|48.129|9.797
88448|Attenweiler|48.133|9.700
88450|Berkheim|48.043|10.082
88451|Dettingen an der Iller|48.100|10.117
88453|Erolzheim|48.090|10.073
88454|Hochdorf|48.026|9.788
88456|Ingoldingen|48.026|9.742
88457|Kirchdorf an der Iller|48.083|10.133
88459|Tannheim|48.000|10.083
88471|Laupheim|48.228|9.879
88477|Schwendi|48.174|9.975
88480|Achstetten|48.259|9.898
88481|Balzheim|48.183|10.083
88483|Burgrieden|48.233|9.933
88484|Gutenzell-Hürbel|48.117|9.983
88486|Kirchberg an der Iller|48.133|10.083
88487|Mietingen|48.183|9.900
88489|Wain|48.189|10.021
88498|Silit-Werke GmbH & Co. KG|48.147|9.484
88499|Emeringen|48.154|9.476
88512|Mengen|48.050|9.330
88515|Langenenslingen|48.148|9.378
88518|Herbertingen|48.067|9.433
88521|Ertingen|48.100|9.467
88524|Uttenweiler|48.150|9.617
88525|Dürmentingen|48.117|9.533
88527|Unlingen|48.167|9.522
88529|Zwiefalten|48.234|9.462
88605|Meßkirch|47.969|9.112
88629|Neue Alno GmbH|47.922|9.254
88630|Pfullendorf|47.926|9.258
88631|Beuron|48.050|8.967
88633|Heiligenberg|47.821|9.313
88634|Herdwangen-Schönach|47.850|9.200
88636|Illmensee|47.862|9.372
88637|Buchheim|48.026|9.000
88639|Wald|47.933|9.167
88660|AOK - Die Gesundheitskasse Bodenseekreis|47.763|9.169
88662|Überlingen|47.770|9.171
88677|Markdorf|47.719|9.390
88682|Salem|47.763|9.290
88690|Uhldingen-Mühlhofen|47.733|9.250
88693|Deggenhausertal|47.800|9.400
88696|Owingen|47.810|9.172
88697|Bermatingen|47.733|9.350
88699|Frickingen|47.814|9.274
88709|Meersburg|47.680|9.294
88718|Daisendorf|47.713|9.268
88719|Stetten|47.690|9.299
89040|Ulm|48.417|9.964
89065|Agentur für Arbeit Ulm|48.402|10.003
89068|Müller GmbH u. Co. KG|48.428|9.985
89069|Universität Ulm|48.424|9.954
89070|Deutsche Telekom AG Niederlassung Ulm|48.398|9.979
89073|Ulm|48.401|9.993
89075|Ulm|48.417|9.963
89077|Ulm|48.398|9.970
89079|Ulm|48.357|9.960
89081|Ulm Jungingen|48.443|9.986
89090|Deutsche Post AG Niederlassung BRIEF Ulm|48.385|10.038
89129|Nerenstetten|48.529|10.124
89134|Blaustein|48.418|9.911
89143|Blaubeuren|48.417|9.792
89150|Laichingen Feldstetten|48.483|9.700
89155|Erbach|48.328|9.887
89160|Dornstadt|48.491|9.898
89165|Dietenheim|48.211|10.072
89168|Niederstotzingen|48.541|10.235
89171|Illerkirchberg|48.317|10.017
89173|Lonsee|48.543|9.920
89174|Altheim (Alb)|48.583|10.033
89176|Asselfingen|48.530|10.192
89177|Ballendorf|48.547|10.070
89179|Beimerstetten|48.483|9.983
89180|Berghülen|48.464|9.781
89182|Bernstadt|48.500|10.026
89183|Holzkirch|48.524|9.994
89185|Hüttisheim|48.280|9.943
89186|Illerrieden|48.270|10.052
89188|Merklingen|48.521|9.734
89189|Neenstetten|48.547|10.020
89191|Nellingen|48.542|9.809
89192|Rammingen|48.518|10.172
89194|Schnürpflingen|48.273|9.993
89195|Staig|48.300|9.991
89197|Weidenstetten|48.553|9.996
89198|Westerstetten|48.519|9.955
89229|AOK Bayern - Die Gesundheitskasse Geschäftsstelle Neu-Ulm|48.397|10.011
89231|Neu-Ulm|48.400|10.017
89233|Neu-Ulm|48.400|10.017
89250|Senden|48.324|10.044
89257|Illertissen|48.223|10.104
89264|Weißenhorn|48.305|10.161
89269|Vöhringen|48.278|10.082
89275|Elchingen|48.450|10.100
89278|Nersingen|48.428|10.124
89281|Altenstadt|48.160|10.114
89284|Pfaffenhofen an der Roth|48.355|10.162
89287|Bellenberg|48.257|10.091
89290|Buch|48.225|10.181
89291|Holzheim|48.383|10.100
89293|Kellmünz|48.122|10.128
89294|Oberroth|48.176|10.189
89296|Osterberg|48.150|10.167
89297|Roggenburg|48.276|10.231
89299|Unterroth|48.196|10.171
89312|Günzburg|48.456|10.277
89331|Burgau|48.432|10.410
89335|Ichenhausen|48.371|10.307
89340|Leipheim|48.450|10.223
89343|Jettingen-Scheppach|48.390|10.438
89344|Aislingen|48.507|10.458
89346|Bibertal|48.400|10.200
89347|Bubesheim|48.433|10.250
89349|Burtenbach|48.340|10.453
89350|Dürrlauingen|48.467|10.429
89352|Ellzee|48.340|10.319
89353|Glött|48.500|10.483
89355|Gundremmingen|48.500|10.400
89356|Haldenwang|48.438|10.448
89358|Kammeltal|48.383|10.367
89359|Kötz|48.417|10.283
89361|Landensberg|48.434|10.524
89362|Offingen|48.483|10.363
89364|Rettenbach|48.459|10.352
89365|Röfingen|48.424|10.443
89367|Waldstetten|48.348|10.294
89368|Winterbach|48.467|10.483
89407|Dillingen an der Donau|48.581|10.495
89415|Lauingen (Donau)|48.565|10.430
89420|Höchstädt an der Donau|48.611|10.568
89423|Gundelfingen an der Donau|48.551|10.369
89426|Wittislingen|48.631|10.424
89428|Syrgenstein|48.661|10.310
89429|Bachhagel|48.632|10.320
89431|Bächingen an der Brenz|48.546|10.313
89432|Binswangen|48.558|10.643
89434|Blindheim|48.631|10.620
89435|Finningen|48.654|10.499
89437|Haunsheim|48.600|10.374
89438|Holzheim|48.514|10.531
89440|Lutzingen|48.650|10.550
89441|Medlingen|48.570|10.316
89443|Schwenningen|48.650|10.650
89444|Villenbach|48.509|10.615
89446|Ziertheim|48.652|10.399
89447|Zöschingen|48.674|10.325
89449|Zusamaltheim|48.531|10.636
89516|Voith GmbH & Co. KGaA (VZ)|48.682|10.159
89517|SBK-Siemens-Betriebskrankenkasse|48.674|10.155
89518|Heidenheim an der Brenz|48.678|10.141
89520|Heidenheim an der Brenz|48.687|10.160
89522|Heidenheim an der Brenz|48.683|10.150
89537|Giengen an der Brenz|48.589|10.206
89542|Herbrechtingen|48.622|10.176
89547|Gerstetten|48.623|10.020
89551|Königsbronn|48.743|10.112
89555|Steinheim am Albuch|48.691|10.064
89558|Böhmenkirch|48.683|9.933
89561|Dischingen|48.700|10.367
89564|Nattheim|48.700|10.242
89567|Sontheim an der Brenz|48.552|10.291
89568|Hermaringen|48.595|10.261
89582|Liebherr-Werk Ehingen GmbH|48.284|9.720
89584|Ehingen an der Donau|48.271|9.634
89597|Munderkingen|48.212|9.643
89601|Schelklingen|48.376|9.733
89604|Allmendingen|48.331|9.724
89605|Altheim|48.328|9.770
89607|Emerkingen|48.212|9.656
89608|Griesingen|48.267|9.783
89610|Oberdischingen|48.300|9.833
89611|Obermarchtal|48.237|9.559
89613|Oberstadion|48.176|9.680
89614|Öpfingen|48.286|9.803
89616|Rottenacker|48.235|9.690
89617|Untermarchtal|48.239|9.610
89619|Unterstadion|48.203|9.688
90051|Sparda-Bank Nürnberg eG|49.446|11.079
90290|Amazon|49.389|11.176
90291|Amazon|49.389|11.176
90292|Amazon|49.389|11.176
90293|Amazon|49.389|11.176
90300|Agentur für Arbeit Nürnberg|49.446|11.077
90310|TeamBank AG|49.429|11.132
90311|Deutsche Post AG Service Team CAS|49.428|11.021
90312|HUK - Coburg|49.448|11.087
90313|AachenMünchener Versicherung AG|49.464|11.119
90316|Familienkasse Bayern-Nord|49.454|11.062
90317|BNP Paribas S.A. Niederlassung Deutschland|48.145|11.485
90318|BNP Paribas S.A. Niederlassung Deutschland|49.448|11.092
90319|GfK SE Nürnberg|49.438|11.070
90321|DeTeFleetServices GmbH|49.459|11.088
90324|interServ GmbH Interscan Zustellurkunden|49.454|11.089
90325|UniCredit Bank GmbH|49.451|11.080
90327|Diehl Versicherungsdienst GmbH|49.448|11.078
90328|PSD Bank Nürnberg eG|49.444|11.095
90329|Deutsche Post AG GB Vertrieb PE I Süd|49.428|11.088
90330|AOK|49.447|11.071
90331|Industrie- und Handelskammer Nürnberg für Mittelfranken|49.453|11.075
90332|HBG Terradur|49.478|11.117
90334|NÜRNBERGER Lebensversicherung AG|49.455|11.119
90335|Bosch Rexroth AG, NuP2/LOG3|49.428|11.045
90336|Zentrum Bayern Familie und Soziales Region Mittelfranken|49.452|11.059
90337|NÜRNBERGER Allgemeine Versicherungs-AG|49.455|11.119
90338|N-ERGIE Aktiengesellschaft|49.448|11.063
90339|Finanzamt Nürnberg-Süd|49.446|11.071
90340|Finanzamt Nürnberg-Nord|49.463|11.066
90341|DeTe Card Service GmbH|49.459|11.088
90344|Ergo Direkt AG|49.459|11.012
90345|Telefonica Germany GmbH & Co. OHG O2|49.428|11.022
90346|Nürnberger Krankenversicherung AG|49.455|11.119
90347|BSQ Bauspar AG AG|49.449|11.063
90351|interServ GmbH Interscan Zustellurkunden|49.454|11.089
90352|Deutsche Post AG Belegarchiv Nürnberg|49.423|11.140
90353|Deutsche Post NL BRIEF Zentrale Nachbuchungsstelle|49.423|11.135
90356|RE-INvent Retail GmbH|49.469|11.085
90357|Deutsche Telekom T-Com|49.459|11.088
90359|interServ GmbH Interscan Zustellurkunden|49.454|11.089
90360|Oberlandesgericht|49.450|11.061
90402|Nürnberg|49.450|11.078
90403|Nürnberg|49.454|11.077
90408|Nürnberg|49.468|11.069
90409|Nürnberg|49.448|11.068
90411|Nürnberg|49.490|11.106
90419|Nürnberg|49.464|11.067
90425|Nürnberg|49.473|11.057
90427|Nürnberg|49.518|11.006
90429|Nürnberg|49.460|11.027
90431|Nürnberg|49.445|11.022
90439|Nürnberg|49.436|11.038
90441|Nürnberg|49.432|11.050
90443|Nürnberg|49.446|11.078
90449|Nürnberg|49.418|11.030
90451|Nürnberg|49.407|11.035
90453|Nürnberg|49.383|11.042
90455|Nürnberg|49.448|11.068
90457|Moorenbrunn|49.398|11.174
90459|Nürnberg|49.440|11.081
90461|Nürnberg|49.436|11.092
90469|Nürnberg|49.409|11.092
90471|Nürnberg|49.417|11.125
90473|Nürnberg|49.404|11.134
90475|Nürnberg|49.407|11.165
90478|Nürnberg|49.443|11.095
90480|Nürnberg|49.437|11.119
90482|Nürnberg|49.464|11.149
90489|Nürnberg|49.459|11.097
90491|Nürnberg|49.474|11.130
90499|Deutsche Post AG Niederlassung BRIEF Nürnberg|49.423|11.135
90511|geobra Brandstätter Stiftung & Co. KG|49.438|10.949
90513|Zirndorf|49.442|10.954
90518|Altdorf|49.386|11.357
90522|Oberasbach|49.423|10.958
90530|Wendelstein|49.352|11.151
90537|Feucht|49.376|11.214
90542|Eckental|49.583|11.250
90546|Möbel Krügel GmbH|49.414|11.014
90547|Stein bei Nürnberg|49.406|10.999
90552|Röthenbach an der Pegnitz|49.483|11.241
90556|Cadolzburg|49.473|10.867
90559|Burgthann|49.352|11.312
90562|Kalchreuth|49.545|11.145
90571|Schwaig|49.469|11.201
90574|Roßtal|49.396|10.889
90579|Langenzenn|49.495|10.792
90584|Allersberg|49.251|11.237
90587|Tuchenbach|49.528|10.888
90592|Schwarzenbruck|49.358|11.243
90596|Schwanstetten|49.325|11.123
90599|Dietenhofen|49.400|10.690
90602|Pyrbaum|49.296|11.287
90607|Rückersdorf|49.498|11.248
90610|Winkelhaid|49.390|11.299
90613|Großhabersdorf|49.400|10.783
90614|Ammerndorf|49.423|10.850
90616|Neuhof an der Zenn|49.457|10.646
90617|Puschendorf|49.524|10.832
90619|Trautskirchen|49.458|10.594
90725|Bayerisches Landesamt für Statistik und Datenverarbeitung|49.469|11.003
90742|Agentur für Arbeit Nebenstelle Fürth|49.465|10.996
90744|PHOENIX Pharmahandel GmbH & Co. KG x|49.474|10.981
90752|Quelle Kundenservice|49.458|11.040
90754|Quelle Shop|49.470|11.018
90762|Fürth|49.471|10.997
90763|Fürth|49.507|10.957
90765|Fürth|49.483|11.004
90766|Fürth|49.486|10.961
90768|Fürth|49.495|10.944
91048|ZBI GmbH|49.594|11.007
91050|Siemens Betriebskrankenkasse|49.585|11.011
91051|Erlanger Tagblatt|49.588|11.004
91052|Erlangen|49.589|11.010
91054|Buckenhof|49.596|11.030
91056|Erlangen|49.599|10.967
91058|Erlangen|49.550|11.004
91060|Siemens AG Healthcare Sector|49.591|11.012
91072|Stadt Herzogenaurach|49.571|10.885
91074|Herzogenaurach|49.568|10.886
91077|Dormitz|49.605|11.131
91080|Marloffstein|49.608|11.063
91083|Baiersdorf|49.658|11.036
91085|Weisendorf|49.623|10.825
91086|Aurachtal|49.583|10.833
91088|Bubenreuth|49.627|11.017
91090|Effeltrich|49.659|11.093
91091|Großenseebach|49.633|10.875
91093|Heßdorf|49.627|10.910
91094|Langensendelbach|49.641|11.071
91096|Möhrendorf|49.633|11.000
91097|Oberreichenbach|49.590|10.769
91099|Poxdorf|49.663|11.071
91124|Stadt Schwabach|49.328|11.028
91125|Schorsch & Co. print + mail service GmbH & Co. KG|49.324|11.044
91126|Schwabach|49.301|11.024
91152|Bayka Bayerische Kabelwerke AG|49.242|11.084
91154|Roth|49.260|11.146
91161|Hilpoltstein|49.191|11.191
91166|Georgensgmünd|49.190|11.017
91171|Greding|49.047|11.357
91174|Spalt|49.175|10.925
91177|Thalmässing|49.088|11.222
91180|Heideck|49.134|11.127
91183|Abenberg|49.243|10.964
91186|Büchenbach|49.268|11.059
91187|Röttenbach|49.150|11.033
91189|Rohr|49.341|10.890
91205|Norton Industriekeramik GmbH|49.507|11.281
91207|Lauf an der Pegnitz|49.514|11.283
91217|Hersbruck|49.511|11.431
91220|Schnaittach|49.560|11.343
91224|Pommelsbrunn|49.504|11.511
91227|Leinburg|49.452|11.310
91230|Happurg|49.494|11.471
91233|Neunkirchen am Sand|49.525|11.320
91235|Velden|49.607|11.513
91236|Alfeld|49.433|11.550
91238|Offenhausen|49.461|11.406
91239|Henfenfeld|49.498|11.391
91241|Kirchensittenbach|49.556|11.422
91242|Ottensoos|49.510|11.342
91244|Reichenschwand|49.514|11.373
91245|Simmelsdorf|49.598|11.339
91247|Vorra|49.557|11.494
91249|Weigendorf|49.498|11.569
91257|Pegnitz|49.752|11.542
91275|Auerbach in der Oberpfalz|49.694|11.621
91278|Pottenstein|49.771|11.408
91281|Kirchenthumbach|49.749|11.725
91282|Betzenstein|49.682|11.418
91284|Neuhaus an der Pegnitz|49.628|11.551
91286|Obertrubach|49.700|11.350
91287|Plech|49.652|11.469
91289|Schnabelwaid|49.812|11.583
91299|Piasten GmbH|49.718|11.062
91301|Forchheim|49.718|11.059
91315|Höchstadt an der Aisch|49.706|10.813
91320|Ebermannstadt|49.782|11.182
91322|Gräfenberg|49.644|11.250
91325|Adelsdorf|49.712|10.895
91327|Gößweinstein|49.769|11.338
91330|Eggolsheim|49.770|11.057
91332|Heiligenstadt|49.863|11.172
91334|Hemhofen|49.683|10.933
91336|Heroldsbach|49.693|10.999
91338|Igensdorf|49.623|11.231
91341|Röttenbach|49.664|10.926
91344|Waischenfeld|49.846|11.348
91346|Wiesenttal|49.800|11.267
91347|Aufseß|49.884|11.227
91349|Egloffstein|49.702|11.258
91350|Gremsdorf|49.695|10.832
91352|Hallerndorf|49.759|10.979
91353|Hausen|49.690|11.032
91355|Hiltpoltstein|49.661|11.323
91356|Kirchehrenbach|49.733|11.150
91358|Kunreuth|49.682|11.143
91359|Leutenbach|49.709|11.172
91361|Pinzberg|49.690|11.102
91362|Pretzfeld|49.755|11.174
91364|Unterleinleiter|49.823|11.189
91365|Weilersbach|49.750|11.117
91367|Weißenohe|49.631|11.254
91369|Wiesenthau|49.713|11.136
91413|Neustadt an der Aisch|49.580|10.611
91438|Bad Windsheim|49.503|10.415
91443|Scheinfeld|49.669|10.466
91448|Emskirchen|49.553|10.713
91452|Wilhermsdorf|49.483|10.716
91456|Diespeck|49.600|10.633
91459|Markt Erlbach|49.494|10.653
91460|Baudenbach|49.625|10.536
91462|Dachsbach|49.641|10.707
91463|Dietersheim|49.556|10.541
91465|Ergersheim|49.517|10.333
91466|Gerhardshofen|49.631|10.691
91468|Gutenstetten|49.617|10.633
91469|Hagenbüchach|49.533|10.767
91471|Illesheim|49.480|10.382
91472|Ipsheim|49.528|10.482
91474|Langenfeld|49.617|10.517
91475|Lonnerstadt|49.699|10.767
91477|Markt Bibart|49.648|10.425
91478|Markt Nordheim|49.591|10.356
91480|Markt Taschendorf|49.701|10.556
91481|Münchsteinach|49.639|10.595
91483|Oberscheinfeld|49.708|10.434
91484|Sugenheim|49.603|10.436
91486|Uehlfeld|49.671|10.720
91487|Vestenbergsgreuth|49.688|10.652
91489|Wilhelmsdorf|49.564|10.737
91511|Forstdirektion Mittelfranken|49.300|10.575
91520|Agentur für Arbeit Ansbach|49.301|10.565
91522|Ansbach|49.305|10.593
91541|Rothenburg ob der Tauber|49.379|10.187
91550|Dinkelsbühl|49.069|10.320
91555|Feuchtwangen|49.163|10.338
91560|Heilsbronn|49.336|10.787
91564|Neuendettelsau|49.283|10.783
91567|Herrieden|49.238|10.504
91572|Bechhofen|49.163|10.556
91575|Windsbach|49.248|10.826
91578|Leutershausen|49.299|10.412
91580|Petersaurach|49.300|10.750
91583|Diebach|49.298|10.227
91586|Lichtenau|49.278|10.687
91587|Adelshofen|49.433|10.167
91589|Aurach|49.250|10.417
91590|Bruckberg|49.360|10.699
91592|Buch am Wald|49.330|10.335
91593|Burgbernheim|49.451|10.324
91595|Burgoberbach|49.233|10.583
91596|Burk|49.133|10.479
91598|Colmberg|49.355|10.412
91599|Dentlein am Forst|49.148|10.423
91601|Dombühl|49.254|10.285
91602|Dürrwangen|49.108|10.385
91604|Flachslanden|49.441|10.522
91605|Gallmersgarten|49.450|10.267
91607|Gebsattel|49.350|10.200
91608|Geslau|49.366|10.315
91610|Insingen|49.300|10.167
91611|Lehrberg|49.346|10.511
91613|Marktbergel|49.442|10.364
91614|Mönchsroth|49.019|10.359
91616|Neusitz|49.372|10.226
91617|Oberdachstetten|49.417|10.433
91619|Obernzenn|49.452|10.467
91620|Ohrenbach|49.471|10.210
91622|Rügland|49.400|10.583
91623|Sachsen|49.290|10.660
91625|Schnelldorf|49.170|10.232
91626|Schopfloch|49.119|10.308
91628|Steinsfeld|49.417|10.217
91629|Weihenzell|49.350|10.617
91631|Wettringen|49.258|10.157
91632|Wieseth|49.167|10.483
91634|Wilburgstetten|49.024|10.395
91635|Windelsbach|49.400|10.300
91637|Wörnitz|49.258|10.242
91639|Wolframs-Eschenbach|49.227|10.728
91709|Finanzamt|49.117|10.765
91710|Gunzenhausen|49.117|10.760
91717|Wassertrüdingen|49.043|10.599
91719|Heidenheim|49.017|10.743
91720|Absberg|49.144|10.881
91722|Arberg|49.144|10.617
91723|Dittenheim|49.055|10.792
91725|Ehingen|49.087|10.541
91726|Gerolfingen|49.053|10.511
91728|Gnotzheim|49.060|10.713
91729|Haundorf|49.176|10.771
91731|Langfurth|49.101|10.454
91732|Merkendorf|49.204|10.704
91734|Mitteleschenbach|49.212|10.798
91735|Muhr am See|49.154|10.718
91737|Ornbau|49.176|10.658
91738|Pfofeld|49.106|10.837
91740|Röckingen|49.055|10.559
91741|Theilenhofen|49.082|10.853
91743|Unterschwaningen|49.080|10.622
91744|Weiltingen|49.039|10.450
91746|Weidenbach|49.198|10.645
91747|Westheim|49.000|10.667
91749|Wittelshofen|49.061|10.481
91757|Treuchtlingen|48.955|10.908
91780|Amtsgericht Weißenburg i. Bay.|49.031|10.971
91781|Weißenburg in Bayern|49.031|10.972
91785|Pleinfeld|49.105|10.982
91788|Pappenheim|48.934|10.974
91790|Raitenbuch|49.040|11.119
91792|Ellingen|49.061|10.968
91793|Alesheim|49.047|10.865
91795|Dollnstein|48.868|11.073
91796|Ettenstatt|49.078|11.055
91798|Höttingen|49.063|11.005
91799|Langenaltheim|48.893|10.931
91801|Markt Berolzheim|49.010|10.845
91802|Meinheim|49.033|10.817
91804|Mörnsheim|48.870|11.008
91805|Polsingen|48.921|10.711
91807|Solnhofen|48.896|10.996
91809|Wellheim|48.820|11.089
92219|Sieh an!|49.444|11.855
92224|Amberg|49.443|11.863
92226|Deutsche Post AG Briefzentrum Amberg|49.395|11.978
92227|Eurodiscount GmbH Aliva|49.312|12.106
92237|Sulzbach-Rosenberg|49.501|11.746
92240|Conrad Electronic SE|49.540|11.944
92241|Conrad Electronic SE|49.540|11.944
92242|Hirschau|49.544|11.946
92245|Kümmersbruck|49.419|11.888
92249|Vilseck|49.615|11.803
92253|Schnaittenbach|49.547|12.002
92256|Hahnbach|49.534|11.803
92259|Neukirchen bei Sulzbach-Rosenberg|49.530|11.626
92260|Ammerthal|49.441|11.762
92262|Birgland|49.417|11.633
92263|Ebermannsdorf|49.394|11.936
92265|Edelsfeld|49.576|11.696
92266|Ensdorf|49.341|11.936
92268|Etzelwang|49.528|11.586
92269|Fensterbach|49.400|12.050
92271|Freihung|49.621|11.908
92272|Freudenberg|49.483|11.983
92274|Gebenbach|49.538|11.872
92275|Hirschbach|49.550|11.533
92277|Hohenburg|49.295|11.799
92278|Illschwang|49.450|11.683
92280|Kastl|49.370|11.683
92281|Königstein|49.608|11.631
92283|Lauterhofen|49.368|11.603
92284|Poppenricht|49.476|11.798
92286|Rieden|49.324|11.942
92287|Schmidmühlen|49.269|11.924
92289|Ursensollen|49.402|11.755
92318|Neumarkt in der Oberpfalz|49.280|11.463
92331|Parsberg|49.158|11.737
92334|Berching|49.107|11.441
92339|Beilngries|49.034|11.474
92342|Freystadt|49.200|11.330
92345|Dietfurt an der Altmühl|49.038|11.584
92348|Berg bei Neumarkt in der Oberpfalz|49.332|11.440
92353|Postbauer-Heng|49.305|11.357
92355|Velburg|49.252|11.634
92358|Seubersdorf in der Oberpfalz|49.157|11.633
92360|Mühlhausen|49.169|11.447
92361|Berngau|49.250|11.400
92363|Breitenbrunn|49.084|11.620
92364|Deining|49.226|11.540
92366|Hohenfels|49.204|11.848
92367|Pilsach|49.321|11.503
92369|Sengenthal|49.233|11.467
92400|AOK Landesverband Bayern Die Gesundheitskasse Zentrale|48.090|11.644
92419|Agentur für Arbeit Schwandorf|49.325|12.110
92421|Schwandorf|49.324|12.099
92422|Agentur für Arbeit Schwandorf|49.328|12.110
92431|Neunburg vorm Wald|49.348|12.386
92436|Bruck in der Oberpfalz|49.249|12.307
92439|Bodenwöhr|49.271|12.302
92442|Wackersdorf|49.317|12.183
92444|Rötz|49.343|12.530
92445|Neukirchen-Balbini|49.291|12.436
92447|Schwarzhofen|49.377|12.345
92449|Steinberg|49.283|12.183
92507|Nabburg|49.453|12.180
92519|Deutsche Steinzeug Cremer & Breuer AG|49.405|12.092
92521|Schwarzenfeld|49.388|12.135
92526|Oberviechtach|49.458|12.417
92530|Conrad Electronic SE|49.532|12.136
92533|Wernberg-Köblitz|49.539|12.161
92536|Pfreimd Pfreimd|49.495|12.183
92539|Schönsee|49.510|12.548
92540|Altendorf|49.406|12.281
92542|Dieterskirchen|49.417|12.417
92543|Guteneck|49.450|12.283
92545|Niedermurach|49.450|12.376
92546|Schmidgaden|49.423|12.092
92548|Schwarzach bei Nabburg|49.410|12.227
92549|Stadlern|49.507|12.612
92551|Stulln|49.417|12.133
92552|Teunz|49.483|12.383
92554|Thanstein|49.383|12.467
92555|Trausnitz|49.521|12.262
92557|Weiding|49.483|12.567
92559|Winklarn|49.427|12.480
92620|Agentur für Arbeit Weiden i. d. OPf.|49.672|12.163
92624|Deutsche Post AG NL Philatelie Versandzentrum|49.681|12.074
92626|Verkaufsstelle für Sammlermünzen der Bundesrepublik Deutschland|49.681|12.074
92627|Deutsche Post AG Sonderstempelstelle Weiden|49.681|12.074
92628|Deutsche Post AG NL Philatelie Versandzentrum|49.681|12.074
92630|Josef Witt GmbH|49.677|12.157
92631|Deutsche Post AG NL Philatelie Versandzentrum|49.681|12.074
92632|Deutsche Post AG NL Philatelie Versandzentrum|49.681|12.074
92633|Agentur für Arbeit Weiden i. d. OPf.|49.672|12.160
92637|Theisseil|49.684|12.192
92648|Vohenstrauß|49.624|12.338
92655|Grafenwöhr|49.699|11.867
92660|Neustadt an der Waldnaab|49.733|12.178
92665|Kirchendemenreuth|49.750|12.130
92670|Windischeschenbach|49.801|12.157
92676|Eschenbach in der Oberpfalz|49.773|11.826
92681|Erbendorf|49.840|12.046
92685|Floß|49.724|12.276
92690|Pressath|49.769|11.940
92693|Eslarn|49.584|12.522
92694|Etzenricht|49.633|12.100
92696|Flossenbürg|49.733|12.350
92697|Georgenberg|49.703|12.421
92699|Bechtsrieth|49.634|12.218
92700|Kaltenbrunn, Oberpfalz|49.650|11.950
92702|Kohlberg|49.591|12.020
92703|Krummennaab|49.833|12.100
92705|Leuchtenberg|49.597|12.258
92706|Luhe-Wildenau|49.584|12.149
92708|Mantel|49.654|12.041
92709|Moosbach|49.589|12.410
92711|Parkstein|49.729|12.068
92712|Pirk|49.633|12.167
92714|Pleystein|49.649|12.406
92715|Püchersreuth|49.750|12.233
92717|Reuth bei Erbendorf|49.844|12.121
92718|Schirmitz|49.650|12.167
92720|Schwarzenbach|49.725|11.998
92721|Störnstein|49.732|12.206
92723|Tännesberg|49.515|12.321
92724|Trabitz|49.800|11.900
92726|Waidhaus|49.642|12.495
92727|Waldthurn|49.672|12.329
92729|Weiherhammer|49.633|12.067
93012|Agentur für Arbeit Regensburg|49.005|12.098
93013|Familienkasse Bayern-Süd|49.005|12.098
93037|UniCredit Bank AG|49.012|12.107
93038|HUK-Coburg|49.013|12.094
93039|Regierung der Oberpfalz|49.016|12.092
93040|Universität|48.999|12.094
93041|E.ON Bayern|49.013|12.096
93042|Universitätsbibliothek|49.005|12.093
93043|Deutsche Post AG Regionaler GB Süd|49.016|12.096
93045|creation L|49.028|12.128
93047|Regensburg|49.017|12.095
93049|Regensburg|49.015|12.058
93051|Regensburg|49.001|12.073
93053|Regensburg|48.996|12.120
93055|Regensburg|49.014|12.143
93057|Regensburg|49.050|12.101
93059|Regensburg|49.031|12.102
93065|Zentrum Bayern Familie und Soziales Region Oberpfalz|49.008|12.116
93066|Staatsanwaltschaft Regensburg|49.013|12.089
93072|Krones AG|48.984|12.190
93073|Neutraubling|48.987|12.201
93077|Bad Abbach|48.938|12.045
93080|Pentling|48.983|12.059
93083|Obertraubling|48.967|12.167
93086|Wörth an der Donau|49.001|12.405
93087|Alteglofsheim|48.917|12.200
93089|Aufhausen|48.872|12.282
93090|Bach an der Donau|49.022|12.304
93092|Barbing|49.000|12.200
93093|Donaustauf|49.033|12.205
93095|Hagelstadt|48.900|12.217
93096|Köfering|48.933|12.200
93098|Mintraching|48.954|12.242
93099|Mötzing|48.894|12.374
93101|Pfakofen|48.858|12.227
93102|Pfatter|48.963|12.383
93104|Riekofen|48.898|12.351
93105|Tegernheim|49.024|12.173
93107|Thalmassing|48.912|12.155
93109|Wiesent|49.017|12.383
93128|Regenstauf|49.120|12.130
93133|Burglengenfeld|49.204|12.044
93138|Lappersdorf|49.047|12.091
93142|Maxhütte-Haidhof|49.200|12.092
93149|Nittenau|49.194|12.267
93152|Nittendorf|49.025|11.961
93155|Hemau|49.038|11.852
93158|Teublitz|49.223|12.087
93161|Sinzing|49.000|12.033
93164|Brunn|49.084|11.893
93167|Falkenstein|49.097|12.488
93170|Bernhardswald|49.091|12.247
93173|Wenzenbach|49.076|12.200
93176|Beratzhausen|49.095|11.810
93177|Altenthann|49.100|12.300
93179|Brennberg|49.067|12.400
93180|Deuerling|49.037|11.910
93182|Duggendorf|49.117|11.917
93183|Holzheim am Forst|49.155|11.979
93185|Michelsneukirchen|49.123|12.553
93186|Pettendorf|49.061|12.008
93188|Pielenhofen|49.072|11.957
93189|Reichenbach|49.183|12.350
93191|Rettenbach|49.067|12.450
93192|Wald|49.150|12.350
93194|Walderbach|49.183|12.383
93195|Wolfsegg|49.107|11.978
93197|Zeitlarn|49.078|12.112
93199|Zell|49.144|12.414
93308|EVD Pfiff GmbH|48.919|11.894
93309|Kelheim|48.917|11.886
93326|Abensberg|48.817|11.850
93333|Neustadt an der Donau|48.807|11.770
93336|Altmannstein|48.899|11.652
93339|Riedenburg|48.964|11.689
93342|Saal an der Donau|48.900|11.933
93343|Essing|48.935|11.790
93345|Hausen|48.859|12.006
93346|Ihrlerstein|48.933|11.867
93348|Kirchdorf|48.771|11.904
93349|Mindelstetten|48.850|11.650
93351|Painten|48.997|11.819
93352|Rohr in Niederbayern|48.767|11.967
93354|Biburg|48.772|11.853
93356|Teugn|48.893|12.012
93358|Train|48.733|11.833
93359|Wildenberg|48.730|11.899
93411|Finanzamt|49.222|12.666
93413|Cham|49.226|12.655
93426|Roding|49.194|12.520
93437|Furth im Wald|49.309|12.842
93444|Kötzting|49.176|12.855
93449|Waldmünchen|49.378|12.709
93453|Neukirchen beim Heiligen Blut|49.259|12.969
93455|Traitsching|49.150|12.650
93458|Eschlkam|49.299|12.916
93462|Lam|49.197|13.050
93464|Tiefenbach|49.433|12.583
93466|Chamerau|49.200|12.750
93468|Miltach|49.162|12.768
93470|Lohberg|49.176|13.105
93471|Arnbruck|49.130|12.998
93473|Arnschwang|49.277|12.816
93474|Arrach|49.191|12.994
93476|Blaibach|49.167|12.817
93477|Gleißenberg|49.317|12.733
93479|Grafenwiesen|49.200|12.883
93480|Hohenwarth|49.200|12.933
93482|Pemfling|49.267|12.617
93483|Pösing|49.233|12.550
93485|Rimbach|49.233|12.883
93486|Runding|49.215|12.762
93488|Schönthal|49.350|12.600
93489|Schorndorf|49.160|12.593
93491|Stamsried|49.268|12.530
93492|Treffelstein|49.422|12.616
93494|Waffenbrunn|49.267|12.667
93495|Weiding|49.263|12.763
93497|Willmering|49.250|12.667
93499|Zandt|49.150|12.733
94028|Agentur für Arbeit Passau|48.572|13.459
94030|Deutsche Post AG NL Filialen FilBzL Passau 11|48.572|13.456
94032|Passau|48.573|13.451
94034|Passau|48.589|13.397
94036|Passau|48.569|13.412
94051|Hauzenberg|48.650|13.627
94060|Pocking|48.401|13.313
94065|Waldkirchen|48.733|13.601
94072|Bad Füssing|48.351|13.312
94078|Freyung|48.809|13.548
94081|Fürstenzell|48.522|13.318
94086|Bad Griesbach im Rottal|48.456|13.194
94089|Neureichenau|48.749|13.747
94094|Rotthalmünster|48.359|13.197
94099|Ruhstorf an der Rott|48.433|13.333
94104|Witzmannsberg|48.721|13.399
94107|Untergriesbach|48.574|13.667
94110|Wegscheid|48.601|13.787
94113|Tiefenbach|48.624|13.400
94116|Hutthurm|48.673|13.472
94118|Jandelsbrunn|48.733|13.700
94121|Salzweg|48.617|13.483
94124|Büchlberg|48.671|13.521
94127|Neuburg am Inn|48.500|13.450
94130|Obernzell|48.555|13.637
94133|Röhrnbach|48.739|13.523
94136|Thyrnau|48.617|13.533
94137|Bayerbach|48.410|13.144
94139|Breitenberg|48.704|13.793
94140|Ering|48.299|13.150
94142|Fürsteneck|48.717|13.467
94143|Grainet|48.800|13.650
94145|Haidmühle|48.826|13.777
94146|Hinterschmiding|48.823|13.604
94148|Kirchham|48.346|13.267
94149|Kößlarn|48.367|13.117
94151|Mauth|48.890|13.585
94152|Neuhaus am Inn|48.461|13.421
94154|Neukirchen vorm Wald|48.683|13.383
94155|Otterskirchen|48.617|13.217
94157|Perlesreut|48.782|13.438
94158|Philippsreut|48.867|13.683
94160|Ringelai|48.813|13.471
94161|Ruderting|48.650|13.417
94163|Saldenburg|48.773|13.356
94164|Sonnen|48.683|13.717
94166|Stubenberg|48.317|13.083
94167|Tettenweis|48.443|13.270
94169|Thurmansbang|48.766|13.316
94209|Regen|48.972|13.128
94227|Zwiesel|49.027|13.246
94232|AZH GmbH|49.080|12.871
94233|Zentrale Bußgeldstelle im Bayer. Polizeiverwaltungsamt|49.075|12.890
94234|Viechtach|49.080|12.886
94239|Zachenberg|48.967|12.983
94244|Teisnach|49.043|12.985
94249|Bodenmais|49.067|13.100
94250|Achslach|48.972|12.935
94252|Bayerisch Eisenstein|49.117|13.200
94253|Bischofsmais|48.918|13.082
94255|Böbrach|49.056|13.035
94256|Drachselsried|49.108|13.012
94258|Frauenau|48.989|13.301
94259|Kirchberg im Wald|48.900|13.183
94261|Kirchdorf im Wald|48.910|13.266
94262|Kollnburg|49.047|12.861
94264|Langdorf|49.015|13.146
94265|Patersdorf|49.017|12.983
94267|Prackenbach|49.095|12.826
94269|Rinchnach|48.950|13.201
94310|MACROTRON AG|48.889|12.623
94312|Deutsche Post AG|48.899|12.656
94315|Straubing|48.881|12.574
94327|Bogen|48.911|12.690
94330|Salching|48.828|12.597
94333|Geiselhöring|48.825|12.396
94336|Windberg|48.946|12.740
94339|Leiblfing|48.776|12.518
94342|Straßkirchen|48.836|12.736
94344|Wiesenfelden|49.041|12.540
94345|Aholfing|48.943|12.469
94347|Ascha|49.000|12.633
94348|Atting|48.894|12.488
94350|Falkenfels|49.004|12.595
94351|Feldkirchen|48.838|12.528
94353|Haibach|49.024|12.716
94354|Haselbach|49.004|12.692
94356|Kirchroth|48.950|12.550
94357|Konzell|49.072|12.711
94359|Loitzendorf|49.085|12.656
94360|Mitterfels|48.976|12.678
94362|Neukirchen|48.975|12.755
94363|Oberschneiding|48.796|12.642
94365|Parkstetten|48.917|12.600
94366|Perasdorf|48.950|12.800
94368|Perkam|48.855|12.440
94369|Rain|48.905|12.469
94371|Rattenberg|49.086|12.749
94372|Rattiszell|49.026|12.659
94374|Schwarzach|48.916|12.811
94375|Stallwang|49.051|12.655
94377|Steinach|48.954|12.607
94379|Sankt Englmar|49.003|12.827
94405|Landau an der Isar|48.672|12.693
94419|Reisbach|48.570|12.628
94424|Arnstorf|48.558|12.817
94428|Eichendorf|48.633|12.856
94431|Pilsting|48.701|12.651
94436|Simbach|48.566|12.739
94437|Mamming|48.652|12.608
94439|Roßbach|48.600|12.933
94447|Plattling|48.779|12.875
94466|Agentur für Arbeit Deggendorf|48.837|12.959
94469|Deggendorf|48.841|12.961
94474|Vilshofen|48.627|13.192
94481|Grafenau|48.858|13.397
94486|Osterhofen|48.700|13.022
94491|Hengersberg|48.773|13.055
94496|Ortenburg|48.546|13.223
94501|Aidenbach|48.570|13.090
94505|Bernried|48.917|12.883
94508|Schöllnach|48.754|13.178
94513|Schönberg|48.840|13.337
94518|Spiegelau|48.915|13.362
94522|Wallersdorf|48.738|12.747
94526|Metten|48.855|12.915
94527|Aholming|48.735|12.910
94529|Aicha vorm Wald|48.676|13.295
94530|Auerbach|48.803|13.100
94532|Außernzell|48.724|13.203
94533|Buchhofen|48.697|12.925
94535|Eging am See|48.714|13.271
94536|Eppenschlag|48.889|13.300
94538|Fürstenstein|48.717|13.333
94539|Grafling|48.895|12.975
94541|Grattersdorf|48.804|13.154
94542|Haarbach|48.500|13.150
94544|Hofkirchen|48.678|13.119
94545|Hohenau|48.850|13.488
94547|Iggensbach|48.730|13.142
94548|Innernzell|48.852|13.275
94550|Künzing|48.667|13.083
94551|Hunding|48.844|13.158
94553|Mariaposching|48.833|12.800
94554|Moos|48.752|12.961
94556|Neuschönau|48.884|13.476
94557|Niederalteich|48.766|13.024
94559|Niederwinkling|48.883|12.800
94560|Offenberg|48.862|12.863
94562|Oberpöring|48.702|12.825
94563|Otzing|48.761|12.809
94565|Erlhof bei Rathsmannsdorf|48.677|13.226
94566|Sankt Oswald-Riedlhütte|48.900|13.417
94568|Sankt Oswald-Riedlhütte|48.900|13.417
94569|Stephansposching|48.817|12.800
94571|Schaufling|48.850|13.067
94572|Schöfweg|48.839|13.229
94574|Wallerfing|48.684|12.880
94575|Windorf|48.624|13.222
94577|Winzer|48.723|13.078
94579|Zenting|48.791|13.260
95025|Fondsdepot Bank GmbH|50.319|11.907
95027|Agentur für Arbeit Hof|50.309|11.910
95028|Hof|50.321|11.917
95030|Hof|50.317|11.896
95032|Hof|50.295|11.910
95098|Rosenthal GmbH|50.176|12.136
95100|Selb|50.171|12.130
95111|Rehau|50.249|12.034
95119|Naila|50.330|11.705
95126|Schwarzenbach an der Saale|50.223|11.935
95131|Schwarzenbach am Wald|50.285|11.625
95138|Bad Steben|50.367|11.644
95145|Oberkotzau|50.262|11.935
95152|Selbitz|50.317|11.750
95158|Kirchenlamitz|50.152|11.948
95163|Weißenstadt|50.102|11.889
95168|Marktleuthen|50.130|12.002
95173|Schönwald|50.200|12.085
95176|Konradsreuth|50.267|11.850
95179|Geroldsgrün|50.333|11.600
95180|Berg|50.375|11.778
95182|Döhlau|50.283|11.950
95183|Trogen|50.367|11.933
95185|Gattendorf|50.322|11.998
95186|Höchstädt im Fichtelgebirge|50.100|12.083
95188|Issigau|50.375|11.721
95189|Köditz|50.333|11.850
95191|Leupoldsgrün|50.300|11.800
95192|Lichtenberg|50.383|11.676
95194|Regnitzlosau|50.300|12.050
95195|Röslau|50.083|11.983
95197|Schauenstein|50.278|11.742
95199|Thierstein|50.106|12.102
95212|Goldner GmbH|50.189|11.797
95213|Münchberg|50.190|11.788
95233|Helmbrechts|50.236|11.716
95234|Sparneck|50.162|11.844
95236|Stammbach|50.145|11.691
95237|Weißdorf|50.183|11.850
95239|Zell|50.133|11.800
95326|Kulmbach|50.101|11.450
95336|Mainleus|50.100|11.377
95339|Wirsberg|50.099|11.593
95346|Stadtsteinach|50.164|11.504
95349|Thurnau|50.025|11.393
95352|Marktleugast|50.173|11.634
95355|Presseck|50.228|11.555
95356|Grafengehaig|50.203|11.594
95358|Guttenberg|50.155|11.565
95359|Kasendorf|50.037|11.352
95361|Ködnitz|50.100|11.533
95362|Kupferberg|50.140|11.578
95364|Ludwigschorgast|50.126|11.560
95365|Rugendorf|50.200|11.467
95367|Trebgast|50.067|11.550
95369|Untersteinach|50.133|11.517
95440|Handwerkskammer für Oberfranken|49.946|11.579
95442|UniCredit Bank AG|49.945|11.578
95444|Bayreuth|49.946|11.576
95445|Bayreuth|49.943|11.559
95447|Bayreuth|49.948|11.578
95448|Bayreuth|49.947|11.599
95455|Deutsche Post AG Niederlassung BRIEF Bayreuth|49.916|11.608
95460|Bad Berneck im Fichtelgebirge|50.046|11.672
95463|Bindlach|49.982|11.614
95466|Kirchenpingarten|49.937|11.753
95469|Speichersdorf|49.871|11.781
95473|Creußen|49.845|11.627
95478|Kemnath|49.870|11.891
95482|Gefrees|50.095|11.738
95485|Warmensteinach|49.993|11.779
95488|Eckersdorf|49.935|11.496
95490|Mistelgau|49.913|11.466
95491|Ahorntal|49.850|11.433
95493|Bischofsgrün|50.051|11.800
95494|Gesees|49.900|11.533
95496|Glashütten|49.887|11.449
95497|Goldkronach|50.011|11.688
95499|Harsdorf|50.033|11.567
95500|Heinersreuth|49.967|11.533
95502|Himmelkron|50.067|11.600
95503|Hummeltal|49.900|11.517
95505|Immenreuth|49.900|11.867
95506|Kastl|49.833|11.900
95508|Kulmain|49.900|11.900
95509|Marktschorgast|50.095|11.655
95511|Mistelbach|49.913|11.513
95512|Neudrossenfeld|50.017|11.500
95514|Neustadt am Kulm|49.817|11.833
95515|Plankenfels|49.883|11.333
95517|Emtmannsberg|49.893|11.675
95519|Schlammersdorf|49.811|11.735
95614|Stadt Marktredwitz|50.006|12.088
95615|Marktredwitz|50.004|12.086
95631|Lapp Insulators GmbH|50.039|12.006
95632|Wunsiedel|50.039|12.003
95643|Tirschenreuth|49.883|12.331
95652|Waldsassen|50.002|12.304
95659|Arzberg|50.058|12.187
95666|Mitterteich|49.949|12.264
95671|Bärnau|49.811|12.433
95676|Wiesau|49.908|12.189
95679|Waldershof|49.981|12.063
95680|Bad Alexandersbad|50.017|12.017
95682|Brand|49.960|11.911
95683|Ebnath|49.950|11.933
95685|Falkenberg|49.858|12.227
95686|Fichtelberg|50.003|11.854
95688|Friedenfels|49.883|12.101
95689|Fuchsmühl|49.923|12.146
95691|Hohenberg an der Eger|50.095|12.220
95692|Konnersreuth|50.011|12.227
95694|Mehlmeisel|49.974|11.862
95695|Mähring|49.911|12.524
95697|Nagel|49.983|11.917
95698|Neualbenreuth|49.980|12.444
95700|Neusorg|49.933|11.967
95701|Pechbrunn|49.967|12.167
95703|Plößberg|49.784|12.310
95704|Pullenreuth|49.933|12.000
95706|Schirnding|50.082|12.227
95707|Thiersheim|50.076|12.127
95709|Tröstau|50.017|11.950
96035|AMN Data Solutions GmbH|52.502|13.407
96039|HappyDigits Service Center|50.739|7.102
96044|Walter Günther|49.921|10.906
96045|Wieland Electric GmbH|49.900|10.898
96047|Bamberg|49.893|10.891
96049|Bamberg|49.880|10.883
96050|Bamberg|49.888|10.918
96052|Bamberg|49.908|10.895
96060|Deutsche Post AG Niederlassung BRIEF Bamberg|49.919|10.922
96061|Arcor AG & Co|49.909|10.872
96063|DB Fernverkehr GmbH c/o GHP|50.107|8.640
96076|GEMA Geschäftsstelle Berlin|52.504|13.346
96077|SPS Deutschland Postfach 100 163|49.919|10.895
96103|Hallstadt|49.929|10.875
96106|Ebern|50.096|10.798
96110|Scheßlitz|49.976|11.033
96114|Hirschaid|49.818|10.989
96117|Memmelsdorf|49.930|10.959
96120|Bischberg|49.911|10.832
96123|Litzendorf|49.914|11.010
96126|Ermershausen|50.202|10.643
96129|Strullendorf|49.844|10.972
96132|Schlüsselfeld|49.756|10.619
96135|Stegaurach|49.865|10.844
96138|Burgebrach|49.828|10.743
96142|Hollfeld|49.938|11.291
96145|Seßlach|50.190|10.842
96146|Altendorf|49.800|11.017
96148|Baunach|49.986|10.852
96149|Breitengüßbach|49.972|10.886
96151|Breitbrunn|50.017|10.700
96152|Burghaslach|49.733|10.601
96154|Burgwindheim|49.827|10.596
96155|Buttenheim|49.804|11.030
96157|Ebrach|49.848|10.497
96158|Frensdorf|49.817|10.867
96160|Geiselwind|49.774|10.471
96161|Gerach|50.033|10.800
96163|Gundelsheim|49.937|10.920
96164|Kemmern|49.955|10.878
96166|Kirchlauter|50.044|10.718
96167|Königsfeld|49.946|11.165
96169|Lauter|49.973|10.788
96170|Priesendorf|49.895|10.721
96172|Mühlhausen|49.754|10.776
96173|Oberhaid|49.932|10.815
96175|Pettstadt|49.830|10.928
96176|Pfarrweisach|50.150|10.733
96178|Pommersfelden|49.767|10.817
96179|Rattelsdorf|50.015|10.889
96181|Rauhenebrach|49.883|10.617
96182|Reckendorf|50.017|10.833
96184|Rentweinsdorf|50.063|10.799
96185|Schönbrunn|49.857|10.690
96187|Stadelhofen|50.003|11.198
96188|Stettfeld|49.972|10.724
96190|Untermerzbach|50.127|10.856
96191|Viereth-Trunstadt|49.922|10.777
96193|Wachenroth|49.752|10.713
96194|Walsdorf|49.867|10.783
96196|Wattendorf|50.033|11.126
96197|Wonsees|49.976|11.300
96199|Zapfendorf|50.018|10.932
96215|Lichtenfels|50.146|11.059
96222|Baur Versand|50.141|11.247
96223|Baur Kaufhaus GmbH|50.141|11.247
96224|Burgkunstadt|50.141|11.252
96231|Bad Staffelstein|50.102|11.001
96237|Ebersdorf|50.329|11.153
96242|Sonnefeld|50.217|11.133
96247|Michelau in Oberfranken|50.168|11.114
96250|Ebensfeld|50.066|10.958
96253|Untersiemau|50.194|10.975
96257|Redwitz an der Rodach|50.178|11.201
96260|Weismain|50.085|11.240
96264|Altenkunstadt|50.125|11.250
96268|Mitwitz|50.251|11.208
96269|Großheirath|50.176|10.950
96271|Grub am Forst|50.230|11.020
96272|Hochstadt am Main|50.150|11.171
96274|Itzgrund|50.150|10.900
96275|Marktzeuln|50.167|11.167
96277|Schneckenlohe|50.212|11.194
96279|Weidhausen bei Coburg|50.203|11.140
96317|Kronach|50.240|11.333
96328|Küps|50.191|11.267
96332|Pressig|50.352|11.310
96337|Ludwigsstadt|50.486|11.387
96342|Stockheim|50.306|11.282
96346|Wallenfels|50.269|11.471
96349|Steinwiesen|50.294|11.463
96352|Wilhelmsthal|50.311|11.373
96355|Tettau|50.470|11.259
96358|Teuschnitz|50.411|11.398
96361|Steinbach am Wald|50.439|11.369
96364|Marktrodach|50.250|11.383
96365|Nordhalben|50.374|11.510
96367|Tschirn|50.400|11.450
96369|Weißenbrunn|50.200|11.350
96435|HUK-Coburg|50.264|10.959
96436|Agentur für Arbeit Coburg|50.267|10.960
96438|HUK24|50.283|10.974
96441|Amtsgericht Coburg Zentrales Mahngericht für Bayern|50.265|10.967
96444|HUK-Coburg|50.264|10.959
96447|HUK-Coburg|50.264|10.959
96448|HUK-Coburg|50.264|10.959
96450|Coburg|50.259|10.964
96465|Neustadt bei Coburg|50.330|11.121
96472|Rödental|50.295|11.041
96475|HABA Sales GmbH & Co. KG|50.338|10.780
96476|Bad Rodach|50.333|10.783
96479|Weitramsdorf|50.256|10.880
96482|Ahorn|50.238|10.954
96484|Meeder|50.321|10.907
96486|Lautertal|50.333|10.967
96487|Dörfles-Esbach|50.283|11.000
96489|Niederfüllbach|50.220|10.991
96515|Sonneberg|50.359|11.175
96523|Steinach|50.441|11.192
96524|Judenbach|50.342|11.232
96528|Schalkau|50.395|11.007
97024|Agentur für Arbeit Würzburg|49.782|9.930
97025|Zentrum Bayern Familie und Soziales (ZBFS)|49.800|9.917
97064|Finanzamt Würzburg|49.796|9.937
97066|HUK -Coburg|49.797|9.941
97067|Theologie im Fernkurs Domschule e. V.|49.794|9.934
97070|Würzburg|49.797|9.934
97072|Würzburg|49.783|9.937
97074|Würzburg|49.780|9.942
97076|Würzburg|49.804|9.977
97078|Würzburg|49.812|9.963
97080|Würzburg|49.802|9.906
97082|Würzburg|49.790|9.921
97084|Würzburg|49.769|9.938
97099|Frankonia Handels GmbH & Co. KG|49.790|10.032
97101|Deutsche Post AG Direkt Marketing Center|49.799|9.947
97103|Deutsche Post AG Niederlassung BRIEF Würzburg|49.799|9.951
97199|Ochsenfurt|49.664|10.062
97204|Höchberg|49.785|9.882
97209|Veitshöchheim|49.833|9.882
97215|Weigenheim|49.544|10.233
97218|Gerbrunn|49.775|9.994
97222|Rimpar|49.857|9.957
97225|Zellingen|49.897|9.818
97227|Edeka Handelsgesellschaft Nordbayern- Sachsen-Thüringen mbH|49.793|10.031
97228|Rottendorf|49.792|10.026
97230|Estenfeld|49.829|10.006
97232|Giebelstadt|49.653|9.944
97234|Reichenberg|49.732|9.915
97236|Randersacker|49.760|9.983
97237|Altertheim|49.717|9.750
97239|Aub|49.553|10.065
97241|Oberpleichfeld|49.888|10.077
97243|Bieberehren|49.517|10.009
97244|Bütthard|49.599|9.880
97246|Eibelstadt|49.724|10.000
97247|Eisenheim|49.883|10.167
97249|Eisingen|49.760|9.831
97250|Erlabrunn|49.860|9.844
97252|Frickenhausen am Main|49.667|10.083
97253|Gaukönigshofen|49.633|10.000
97255|Gelchsheim|49.583|10.011
97256|Geroldshausen|49.684|9.902
97258|Ippesheim|49.591|10.129
97259|Greußenheim|49.817|9.767
97261|Güntersleben|49.870|9.905
97262|Hausen bei Würzburg|49.933|10.017
97264|Helmstadt|49.762|9.708
97265|Hettstadt|49.799|9.815
97267|Himmelstadt|49.924|9.802
97268|Kirchheim|49.656|9.858
97270|Kist|49.743|9.844
97271|Kleinrinderfeld|49.700|9.845
97273|Kürnach|49.850|10.033
97274|Leinach|49.862|9.805
97276|Margetshöchheim|49.837|9.864
97277|Neubrunn|49.731|9.672
97279|Prosselsheim|49.863|10.127
97280|Remlingen|49.805|9.695
97282|Retzstadt|49.913|9.882
97283|Riedenheim|49.557|9.978
97285|Röttingen|49.502|9.954
97286|Sommerhausen|49.705|10.021
97288|Theilheim|49.754|10.031
97289|Thüngen|49.941|9.859
97291|Thüngersheim|49.878|9.849
97292|Uettingen|49.788|9.705
97294|Unterpleichfeld|49.869|10.044
97295|Waldbrunn|49.759|9.804
97297|Waldbüttelbrunn|49.788|9.847
97299|Zell am Main|49.812|9.870
97318|Biebelried|49.753|10.117
97320|Großlangheim|49.760|10.148
97332|Volkach|49.864|10.228
97334|Nordheim am Main|49.840|10.196
97337|Dettelbach|49.803|10.165
97340|Martinsheim|49.665|10.148
97342|Seinsheim|49.659|10.164
97346|Iphofen|49.702|10.260
97348|Rödelsee|49.687|10.250
97350|Mainbernheim|49.708|10.219
97353|Wiesentheid|49.794|10.345
97355|Abtswind|49.765|10.340
97357|Prichsenstadt|49.819|10.348
97359|Schwarzach am Main|49.800|10.230
97412|Schweinfurt|50.050|10.233
97418|Agentur für Arbeit Schweinfurt|50.043|10.220
97419|Bosch Rexroth AG|50.037|10.212
97420|Stadtverwaltung|50.042|10.232
97421|Schweinfurt|50.044|10.227
97422|Schweinfurt|50.054|10.244
97424|Schweinfurt|50.035|10.206
97437|Haßfurt|50.035|10.516
97440|Werneck|49.982|10.099
97447|Frankenwinheim|49.894|10.331
97450|Arnstein|49.978|9.970
97453|Schonungen|50.050|10.308
97456|Dittelbrunn|50.072|10.220
97461|Hofheim in Unterfranken|50.137|10.523
97464|Niederwerrn|50.062|10.183
97469|Gochsheim|50.017|10.283
97475|Zeil am Main|50.002|10.610
97478|Knetzgau|49.983|10.550
97483|Eltmann|49.971|10.667
97486|Königsberg in Bayern|50.081|10.568
97488|Stadtlauringen|50.187|10.362
97490|Poppenhausen|50.100|10.142
97491|Aidhausen|50.150|10.433
97493|Bergrheinfeld|50.010|10.181
97494|Bundorf|50.217|10.517
97496|Burgpreppach|50.142|10.650
97497|Dingolshausen|49.907|10.390
97499|Donnersdorf|49.967|10.417
97500|Ebelsbach|49.986|10.674
97502|Euerbach|50.062|10.137
97503|Gädheim|50.033|10.350
97505|Geldersheim|50.043|10.156
97506|Grafenrheinfeld|50.000|10.200
97508|Grettstadt|49.983|10.317
97509|Kolitzheim|49.917|10.233
97511|Lülsfeld|49.868|10.321
97513|Michelau im Steigerwald|49.900|10.433
97514|Oberaurach|49.927|10.633
97516|Oberschwarzach|49.861|10.410
97517|Rannungen|50.165|10.205
97519|Riedbach|50.100|10.467
97520|Röthlein|49.983|10.217
97522|Sand am Main|49.983|10.600
97523|Schwanfeld|49.922|10.139
97525|Schwebheim|49.990|10.248
97526|Sennfeld|50.039|10.260
97528|Sulzdorf an der Lederhecke|50.241|10.563
97529|Sulzheim|49.950|10.333
97531|Theres|50.011|10.428
97532|Üchtelhausen|50.092|10.269
97534|Waigolshausen|49.964|10.120
97535|Wasserlosen|50.095|10.030
97537|Wipfeld|49.917|10.167
97539|Wonfurt|50.017|10.467
97615|Stadtverwaltung|50.325|10.218
97616|Bad Neustadt an der Saale|50.315|10.209
97618|Wülfershausen an der Saale|50.333|10.253
97631|Bad Königshofen im Grabfeld|50.301|10.469
97633|Aubstadt|50.318|10.422
97638|Mellrichstadt|50.428|10.303
97640|Hendungen|50.403|10.288
97645|Ostheim vor der Rhön|50.460|10.231
97647|Nordheim vor der Rhön|50.489|10.170
97650|Fladungen|50.520|10.146
97653|Bischofsheim an der Rhön|50.402|10.008
97654|Bastheim|50.401|10.204
97656|Oberelsbach|50.441|10.117
97657|Sandberg|50.348|10.008
97659|Schönau an der Brend|50.381|10.104
97685|Bayerisches Staatsbad Bad Kissingen GmbH|50.197|10.077
97688|Bad Kissingen|50.202|10.078
97702|Münnerstadt|50.246|10.202
97705|Burkardroth|50.271|9.992
97708|Bad Bocklet|50.267|10.079
97711|Maßbach|50.192|10.297
97714|Oerlenbach|50.150|10.133
97717|Euerdorf|50.148|10.023
97720|Nüdlingen|50.221|10.123
97723|Oberthulba|50.199|9.959
97724|Burglauer|50.276|10.179
97725|Elfershausen|50.147|9.961
97727|Fuchsstadt|50.108|9.934
97729|Ramsthal|50.140|10.068
97737|Gemünden am Main|50.050|9.706
97753|Karlstadt|49.960|9.772
97762|Hammelburg|50.116|9.891
97769|Bad Brückenau|50.309|9.790
97772|Wildflecken|50.378|9.911
97773|Aura im Sinngrund|50.178|9.575
97775|Burgsinn|50.150|9.651
97776|Eußenheim|49.986|9.809
97778|Fellen|50.150|9.583
97779|Geroda|50.281|9.896
97780|Gössenheim|50.017|9.783
97782|Gräfendorf|50.123|9.741
97783|Karsbach|50.041|9.785
97785|Mittelsinn|50.192|9.617
97786|Motten|50.396|9.773
97788|Neuendorf|50.033|9.650
97789|Oberleichtersbach|50.283|9.800
97791|Obersinn|50.209|9.616
97792|Riedenberg|50.320|9.861
97794|Rieneck|50.093|9.648
97795|Schondra|50.268|9.863
97797|Wartmannsroth|50.167|9.783
97799|Zeitlofs|50.262|9.672
97813|Bosch Rexroth AG|49.999|9.575
97814|Bosch Rexroth AG|50.014|9.590
97816|Lohr am Main|49.989|9.572
97828|Marktheidenfeld|49.845|9.604
97833|Frammersbach|50.065|9.469
97834|Birkenfeld|49.859|9.696
97836|Bischbrunn|49.870|9.489
97837|Erlenbach bei Marktheidenfeld|49.819|9.627
97839|Esselbach|49.855|9.526
97840|Hafenlohr|49.869|9.602
97842|Karbach|49.867|9.638
97843|Neuhütten|50.000|9.417
97845|Neustadt am Main|49.930|9.568
97846|Partenstein|50.042|9.520
97848|Rechtenbach|49.983|9.508
97849|Roden|49.896|9.626
97851|Rothenfels|49.891|9.593
97852|Schollbrunn|49.835|9.464
97854|Steinfeld|49.953|9.669
97855|Triefenstein|49.801|9.607
97857|Urspringen|49.902|9.671
97859|Wiesthal|50.033|9.433
97877|Wertheim|49.759|9.508
97892|Kreuzwertheim|49.768|9.518
97896|Freudenberg|49.754|9.328
97900|Külsheim|49.669|9.524
97901|Altenbuch|49.829|9.401
97903|Collenberg|49.743|9.320
97904|Dorfprozelten|49.781|9.380
97906|Faulbach|49.785|9.444
97907|Hasloch|49.792|9.494
97909|Stadtprozelten|49.785|9.412
97922|Lauda-Königshofen|49.565|9.708
97941|Tauberbischofsheim|49.625|9.663
97944|Boxberg|49.480|9.640
97947|Grünsfeld|49.609|9.747
97950|Großrinderfeld|49.665|9.734
97953|Königheim|49.620|9.596
97956|Werbach|49.671|9.639
97957|Wittighausen|49.619|9.842
97959|Assamstadt|49.428|9.686
97980|Bad Mergentheim|49.492|9.774
97990|Weikersheim|49.479|9.900
97993|Creglingen|49.469|10.031
97996|Niederstetten|49.400|9.919
97999|Igersheim|49.494|9.817
98496|Agentur für Arbeit Thüringen Südwest|50.611|10.685
98497|Agentur für Arbeit Thüringen Südwest|50.611|10.685
98523|AOK PLUS - Die Gesundheitskasse für Sachsen und Thüringen|50.637|10.701
98527|Suhl|50.608|10.696
98528|Suhl|50.600|10.700
98529|Suhl|50.600|10.700
98530|Oberstadt|50.567|10.573
98544|Zella-Mehlis|50.656|10.661
98547|Kühndorf|50.641|10.511
98553|Sankt Kilian|50.530|10.720
98554|Benshausen|50.650|10.600
98559|Oberhof|50.691|10.759
98574|Schmalkalden|50.721|10.444
98587|Rotterode|50.700|10.565
98590|Schwallungen|50.706|10.300
98593|Floh-Seligenthal|50.772|10.468
98596|Trusetal|50.783|10.417
98597|Heßles|50.752|10.367
98599|Brotterode|50.824|10.444
98610|Rhön-Rennsteig-Sparkasse Meiningen|50.575|10.416
98617|Bauerbach|50.529|10.433
98630|Mendhausen|50.389|10.517
98631|Queienfeld|50.454|10.439
98634|Kaltensundheim|50.610|10.200
98639|Rippershausen|50.625|10.392
98646|Reurieth|50.433|10.650
98660|Beinerstadt|50.492|10.624
98663|Westhausen|50.267|10.673
98666|Masserberg|50.520|10.971
98667|Schleusegrund|50.523|10.867
98669|Schlechtsart|50.369|10.716
98673|Brünn|50.449|10.856
98678|Sachsenbrunn|50.447|10.950
98693|Ilmenau|50.703|10.904
98701|Böhlen|50.594|11.026
98704|Wolfsberg|50.689|10.980
98708|Gehren|50.648|11.005
98711|Schmiedefeld am Rennsteig|50.596|10.836
98714|Stützerbach|50.633|10.867
98716|Geschwenda|50.716|10.837
98724|Lauscha|50.493|11.149
98739|Piesau|50.525|11.217
98743|Gräfenthal|50.525|11.307
98744|Cursdorf|50.583|11.147
98746|Mellenbach-Glasbach|50.559|11.068
98749|Scheibe-Alsbach|50.471|11.062
99060|Zalando Logistics SE & Co. KG|50.978|11.131
99068|Agentur für Arbeit Thüringen Mitte|50.959|11.044
99073|OBI Bau- und Heimwerkermärkte GmbH & Co. Franchise Center KG Abt. REWE/ZRP Erfurt|51.001|11.000
99075|Deutsche Post, Geschäftsbereich Vertrieb Direkt Marketing Center|50.978|11.130
99077|Commerzbank AG Erfurt|50.979|11.036
99078|Mobilcom Cityline GmbH|50.979|11.036
99079|N.L. Chrestensen Erfurter Samen- und Pflanzenzucht GmbH|50.978|11.027
99080|Mitteldeutscher Rundfunk Landesfunkhaus Thüringen|50.962|10.995
99081|Deutsche Versicherungs AG Allianz|50.973|11.028
99084|Erfurt|50.975|11.030
99085|Erfurt|50.995|11.053
99086|Erfurt|50.994|11.028
99087|Erfurt|51.021|11.035
99089|Erfurt|50.997|11.008
99091|Erfurt|51.014|10.993
99092|Erfurt|50.973|10.979
99094|Erfurt|50.983|11.033
99095|Erfurt|51.050|11.050
99096|Erfurt|50.964|11.041
99097|Erfurt|50.983|11.033
99098|Erfurt|50.983|11.033
99099|Erfurt|50.975|11.064
99100|Gierstädt/Kleinfahner|51.049|10.846
99102|Klettbach|50.909|11.095
99111|Stadtverwaltung Erfurt Abteilung Zentrale Dienste|50.979|11.036
99112|HUK-Coburg|50.979|11.036
99113|Bundesarbeitsgericht|50.977|11.013
99114|Deutsche Post AG Niederlassung BRIEF Erfurt|50.978|11.123
99115|CSG GmbH|50.972|10.961
99116|Vodafone Customer Care GmbH|50.972|10.960
99117|Deutsche Rentenversicherung Erfurt|50.959|11.052
99130|Marlishausen|50.822|11.017
99189|Elxleben|51.083|10.934
99192|Gamstädt|50.922|10.890
99195|Eckstedt|51.083|11.100
99198|Großmölsen|51.033|11.133
99310|Witzleben|50.838|11.017
99326|Stadtilm|50.755|11.083
99330|Gräfenroda|50.762|10.794
99334|Elxleben|50.873|11.043
99338|Neusiß|50.764|10.875
99420|Staatliche Lotterie-Einnahme Harry Neugebauer|50.979|11.329
99421|Bauhaus Universität Weimar|50.982|11.327
99423|Weimar|50.980|11.326
99425|Weimar|50.983|11.317
99427|Weimar|50.987|11.316
99428|Utzberg|50.980|11.218
99437|Zentralklinik Bad Berka GmbH|50.890|11.266
99438|Troistedt|50.921|11.291
99439|Schwerstedt|51.050|11.300
99441|Großschwabhausen|50.933|11.448
99444|Blankenhain|50.860|11.344
99448|Kranichfeld|50.867|11.191
99510|Kapellendorf|51.059|11.470
99518|Großheringen|51.083|11.585
99610|Großbrembach|51.133|11.223
99625|Schillingstedt|51.200|11.271
99628|Buttstädt|51.138|11.400
99631|Herrnschwende|51.217|11.069
99634|Schwerstedt|51.156|10.967
99636|Rastenberg|51.188|11.377
99638|Griefstedt|51.250|11.117
99706|Sondershausen|51.370|10.870
99707|Göllingen|51.353|11.020
99713|Helbedündorf|51.275|10.765
99718|Topfstedt|51.250|10.944
99734|Nordhausen|51.502|10.796
99735|Nohra|51.479|10.721
99738|Agentur für Arbeit Thüringen Nord|51.497|10.789
99752|Kraja|51.458|10.553
99755|Hohenstein|51.538|10.621
99759|Großlohra|51.415|10.590
99762|Buchholz|51.550|10.867
99765|Uthleben|51.449|10.893
99768|Ilfeld|51.576|10.785
99815|Deutsche Post AG Filialbezirksleitung|50.974|10.318
99817|Eisenach|50.981|10.315
99819|Marksuhl|50.933|10.267
99820|Behringen|51.022|10.510
99826|Lauterbach|51.080|10.334
99830|Treffurt|51.137|10.234
99831|Creuzburg|51.060|10.215
99834|Oberellen|50.967|10.159
99837|Berka/Werra|50.929|10.029
99842|Ruhla|50.893|10.366
99846|Seebach|50.917|10.417
99848|Wutha-Farnroda|50.963|10.405
99867|Gotha|50.948|10.702
99869|Emleben|50.984|10.724
99878|BSPayone GmbH|50.917|10.562
99880|Mechterstädt|50.938|10.584
99885|Luisenthal|50.808|10.734
99887|Georgenthal|50.842|10.700
99891|Emsetal|50.885|10.459
99893|Citicorp Kartenservice GmbH|50.917|10.562
99894|Friedrichroda|50.858|10.589
99897|Tambach-Dietharz|50.792|10.616
99947|Neunheilingen|51.167|10.650
99955|Urleben|51.183|10.817
99958|Großvargula|51.096|10.758
99974|Mühlhausen|51.236|10.450
99976|Lengenfeld unterm Stein|51.200|10.217
99986|Niederdorla|51.142|10.436
99988|Heyerode|51.173|10.290
99991|Altengottern|51.148|10.562
99994|Schlotheim|51.240|10.671
99996|Obermehler|51.289|10.580
99998|Mühlhausen/Thüringen|51.212|10.562$plz$, E'\n') z
on conflict (plz) do update set place = excluded.place, lat = excluded.lat, lon = excluded.lon;
