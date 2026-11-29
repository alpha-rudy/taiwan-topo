# The TN overlay theme (MOI_OSM_tn_style.zip): a transparent background,
# hillshading, no landcover, its own coastlines and the TN-REMOVED parts left
# out; tn_res/ here is laid over the Rudy theme's resources. Made from
# styles/mapsforge_style/MOI_OSM.xml by STYLE_DERIVED in mk/styles.mk.
s/outside="#FFFFFF"/outside="#00FFFFFF"/g
s,<!-- hillshading -->,<hillshading />,g
/TN-REMOVED-FROM/,/TN-REMOVED-TO/d
/-- coastlines-body --/ r styles/mapsforge_tn/coastlines.part
s/id="elmt-landcover" enabled="true"/id="elmt-landcover" enabled="false"/g
