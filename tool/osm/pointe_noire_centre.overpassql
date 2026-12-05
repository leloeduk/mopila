[out:json][timeout:180][bbox:-4.807,11.836,-4.786,11.863];
(
 way["highway"~"^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|service|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link|road)$"];
 way["building"];
 node["highway"~"traffic_signals|stop|give_way|crossing"];
 way["natural"~"coastline|water|beach|wood|scrub"];
 way["landuse"];
 way["leisure"~"park|pitch|garden"];
 way["railway"="rail"];
 node["natural"="tree"];
 node["amenity"]["name"];
 way["amenity"]["name"];
);
out geom qt;
