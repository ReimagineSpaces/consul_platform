(function() {
  "use strict";

  App.Map = {
    maps: [],
    
    initialize: function() {
      $("*[data-map]:visible").each(function() {
        App.Map.initializeMap(this);
      });
    },

    destroy: function() {
      App.Map.maps.forEach(function(map) {
        map.off();
        map.remove();
      });
      App.Map.maps = [];
    },

    initializeMap: function(element) {
      var createMarker, editable, geozoneLayers, investmentsMarkers, map, marker, markerClustering,
        markerData, markerIcon, markers, moveOrPlaceMarker, removeMarker, removeMarkerSelector;

      App.Map.cleanInvestmentCoordinates(element);
      removeMarkerSelector = $(element).data("marker-remove-selector");
      investmentsMarkers = $(element).data("marker-investments-coordinates");
      editable = $(element).data("marker-editable");
      markerClustering = $(element).data("marker-clustering");

      markers = markerClustering
        ? L.markerClusterGroup({ chunkedLoading: true })
        : L.layerGroup();

      marker = null;
      markerIcon = L.divIcon({
        className: "map-marker",
        iconSize: [30, 30],
        iconAnchor: [15, 40],
        html: '<div class="map-icon"></div>'
      });

      createMarker = function(latitude, longitude) {
        var newMarker, markerLatLng;
        markerLatLng = new L.LatLng(latitude, longitude);
        newMarker = L.marker(markerLatLng, {
          icon: markerIcon,
          draggable: editable
        });
        if (editable) {
          newMarker.on("dragend", function() {
            App.Map.updateFormfields(map, newMarker);
          });
        }
        markers.addLayer(newMarker);
        return newMarker;
      };

      removeMarker = function() {
        if (marker) {
          map.removeLayer(marker);
          marker = null;
        }
        App.Map.clearFormfields(element);
      };

      moveOrPlaceMarker = function(e) {
        if (marker) {
          marker.setLatLng(e.latlng);
        } else {
          marker = createMarker(e.latlng.lat, e.latlng.lng);
        }
        App.Map.updateFormfields(map, marker);
      };

      map = App.Map.leafletMap(element);
      App.Map.maps.push(map);
      App.Map.addAttribution(map);

      // NEW: Add ArcGIS Feature Layer (toggleable)
      var arcgisLayer = null;
      var arcgisLayerVisible = false;
      var apiKeyMeta = document.querySelector('meta[name="arcgis_api_key"]');
      var arcgisKey = apiKeyMeta ? apiKeyMeta.content : null;

      if (window.L && L.esri && arcgisKey) {
        if (typeof L.esri.setApiKey === "function") {
          L.esri.setApiKey(arcgisKey);
        }

        arcgisLayer = L.esri.featureLayer({
          url: $(element).data("arcgis-feature-url"),
          style: function() { return { color: "#3388FF", weight: 2 }; }
        });
        // Do NOT add to map by default
      }

      // After map is rendered, append toggle checkbox and Run Notebook button
      // assuming there’s a placeholder container after the map
      var $mapContainer = $(element).parent(); // adjust as needed
      var toggleHtml = '';
      if (arcgisLayer) {
        toggleHtml = `
          <label style="display:block; margin-top:8px;">
            <input type="checkbox" class="arcgis-toggle" data-map-id="${element.id}">
            Toggle ArcGIS Layer
          </label>
        `;
      }
      var buttonHtml = `
        <button type="button" class="run-notebook" data-map-id="${element.id}">
          Run Notebook & Refresh Layer
        </button>
      `;
      $mapContainer.append(toggleHtml + buttonHtml);

      // Event listeners
      $mapContainer.find(".arcgis-toggle").on("change", function() {
        var checked = $(this).is(":checked");
        if (arcgisLayer) {
          if (checked && !arcgisLayerVisible) {
            arcgisLayer.addTo(map);
            arcgisLayerVisible = true;
          } else if (!checked && arcgisLayerVisible) {
            map.removeLayer(arcgisLayer);
            arcgisLayerVisible = false;
          }
        }
      });

      $mapContainer.find(".run-notebook").on("click", function() {
        fetch("/trigger-notebook", { method: "POST" })
          .then(function(resp) { return resp.json(); })
          .then(function(data) {
            if (data.success && arcgisLayer) {
              arcgisLayer.refresh();
            } else {
              alert("Error triggering notebook or refreshing layer.");
            }
          })
          .catch(function() {
            alert("Network error while triggering notebook.");
          });
      });

      markerData = App.Map.markerData(element);
      if (markerData.lat && markerData.long && !investmentsMarkers) {
        marker = createMarker(markerData.lat, markerData.long);
      }
      if (editable) {
        $(removeMarkerSelector).on("click", removeMarker);
        map.on("zoomend", function() {
          if (marker) {
            App.Map.updateFormfields(map, marker);
          }
        });
        map.on("click", moveOrPlaceMarker);
      }

      App.Map.addInvestmentsMarkers(investmentsMarkers, createMarker);
      geozoneLayers = App.Map.geozoneLayers(map);
      App.Map.addGeozones(map, geozoneLayers);
      App.Map.addLayerControl(map, geozoneLayers);

      map.addLayer(markers);
    },

    // ... rest of your existing methods remain unchanged ...

    addAttribution: function(map) {
      var element = map._container;
      var mapTilesProvider = $(element).data("map-tiles-provider");
      var mapAttribution = $(element).data("map-tiles-provider-attribution");

      map.attributionControl.setPrefix(App.Map.attributionPrefix());
      L.tileLayer(mapTilesProvider, { attribution: mapAttribution }).addTo(map);
    },

    // ... remaining methods like geozoneLayers, geozoneLayer, validCoordinates, etc. ...

  };
}).call(this);
