// Extends Consul's App.Map (app/assets/javascripts/map.js) instead of
// replacing it, so every core map feature keeps working and upgrades of
// Consul keep reaching this code.
//
// Adds an optional ArcGIS Feature Layer to maps inside a wrapper with a
// `data-arcgis-feature-url` attribute (see Proposals::MapComponent), with a
// checkbox to show or hide it. The layer is hidden by default.
//
// Optional: when the wrapper also has `data-notebook-trigger-url`, a button
// posts to that URL and refreshes the layer when the server answers
// `{ "success": true }`.
(function() {
  "use strict";

  var consulInitializeMap = App.Map.initializeMap;

  App.Map.initializeMap = function(element) {
    consulInitializeMap(element);
    App.Map.addArcgisLayer(App.Map.maps[App.Map.maps.length - 1], element);
  };

  App.Map.addArcgisLayer = function(map, element) {
    var $wrapper = $(element).closest("[data-arcgis-feature-url]");
    var url = $wrapper.data("arcgis-feature-url");
    var notebookUrl = $wrapper.data("notebook-trigger-url");
    var apiKeyMeta = document.querySelector("meta[name='arcgis_api_key']");
    var layer, $controls, $toggle, $button;

    if (!map || !url || !window.L || !L.esri) {
      return;
    }

    layer = L.esri.featureLayer({
      url: url,
      token: apiKeyMeta ? apiKeyMeta.content : undefined,
      style: function() {
        return { color: "#3388ff", weight: 2 };
      }
    });

    // Turbolinks restores cached pages with the controls already in place
    $wrapper.find(".arcgis-layer-controls").remove();
    $controls = $("<div class='arcgis-layer-controls'></div>");

    $toggle = $("<input type='checkbox'>").attr("id", element.id + "-arcgis-toggle");
    $toggle.on("change", function() {
      if (this.checked) {
        layer.addTo(map);
      } else {
        map.removeLayer(layer);
      }
    });
    $controls.append(
      $("<label></label>").attr("for", $toggle.attr("id"))
        .text($wrapper.data("arcgis-layer-label") || "ArcGIS")
        .prepend($toggle, " ")
    );

    if (notebookUrl) {
      $button = $("<button type='button' class='button hollow small'></button>")
        .text($wrapper.data("notebook-trigger-label") || "Run notebook");
      $button.on("click", function() {
        App.Map.triggerNotebook(notebookUrl, layer);
      });
      $controls.append($button);
    }

    $(element).after($controls);
  };

  App.Map.triggerNotebook = function(url, layer) {
    $.ajax({ url: url, method: "POST", dataType: "json" })
      .done(function(data) {
        if (data && data.success) {
          layer.refresh();
        } else {
          window.alert("Error triggering notebook or refreshing layer.");
        }
      })
      .fail(function() {
        window.alert("Network error while triggering notebook.");
      });
  };
}).call(this);
