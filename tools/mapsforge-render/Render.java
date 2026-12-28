import java.awt.Graphics2D;
import java.awt.image.BufferedImage;
import java.io.File;
import java.util.HashSet;
import java.util.Set;
import java.util.logging.Level;
import java.util.logging.Logger;
import javax.imageio.ImageIO;
import org.mapsforge.core.graphics.TileBitmap;
import org.mapsforge.core.model.Tile;
import org.mapsforge.core.util.MercatorProjection;
import org.mapsforge.map.awt.graphics.AwtGraphicFactory;
import org.mapsforge.map.datastore.MultiMapDataStore;
import org.mapsforge.map.layer.cache.InMemoryTileCache;
import org.mapsforge.map.layer.renderer.DatabaseRenderer;
import org.mapsforge.map.layer.renderer.RendererJob;
import org.mapsforge.map.model.DisplayModel;
import org.mapsforge.map.reader.MapFile;
import org.mapsforge.map.rendertheme.ExternalRenderTheme;
import org.mapsforge.map.rendertheme.XmlRenderThemeStyleLayer;
import org.mapsforge.map.rendertheme.rule.RenderThemeFuture;

/**
 * Draw one spot of a .map with a Mapsforge theme, one PNG per zoom level.
 * Usage: Render map theme.xml style|- lat lon zoom[,zoom...] width height scale out-prefix [detail]
 * The map may be several, separated by commas, drawn as one.
 * detail enlarges text, icons and lines but not the ground, as some apps do.
 * "-" as the style takes the theme's default menu entry with its default layers.
 */
public class Render {
    public static void main(String[] a) throws Exception {
        // svgSalamander warns for each symbol that asks for a font we lack.
        Logger.getLogger("").setLevel(Level.SEVERE);
        String style = a[2];
        double lat = Double.parseDouble(a[3]), lon = Double.parseDouble(a[4]);
        int width = Integer.parseInt(a[6]), height = Integer.parseInt(a[7]);
        DisplayModel model = new DisplayModel();
        model.setUserScaleFactor(Float.parseFloat(a[8]));
        int size = model.getTileSize();
        if (a.length > 10) {
            model.setFixedTileSize(size);
            model.setUserScaleFactor(Float.parseFloat(a[8]) * Float.parseFloat(a[10]));
        }

        ExternalRenderTheme theme = new ExternalRenderTheme(new File(a[1]), menu -> {
            String id = style.equals("-") ? menu.getDefaultValue() : style;
            XmlRenderThemeStyleLayer base = menu.getLayer(id);
            if (base == null) throw new IllegalArgumentException("no style " + id);
            Set<String> cats = new HashSet<>(base.getCategories());
            for (XmlRenderThemeStyleLayer o : base.getOverlays())
                if (o.isEnabled()) cats.addAll(o.getCategories());
            return cats;
        });
        RenderThemeFuture future = new RenderThemeFuture(AwtGraphicFactory.INSTANCE, theme, model);
        future.run();
        future.get();

        MultiMapDataStore map = new MultiMapDataStore(MultiMapDataStore.DataPolicy.RETURN_ALL);
        for (String m : a[0].split(",")) map.addMapDataStore(new MapFile(new File(m)), false, false);
        for (String z : a[5].split(",")) {
            byte zoom = Byte.parseByte(z);
            long mapSize = MercatorProjection.getMapSize(zoom, size);
            long left = Math.round(MercatorProjection.longitudeToPixelX(lon, mapSize)) - width / 2;
            long top = Math.round(MercatorProjection.latitudeToPixelY(lat, mapSize)) - height / 2;
            // The cache has to hold every tile: labels that cross an edge are
            // drawn on the next tile only while its neighbour is still cached.
            InMemoryTileCache cache = new InMemoryTileCache(1000);
            DatabaseRenderer renderer = new DatabaseRenderer(
                map, AwtGraphicFactory.INSTANCE, cache, null, true, false, null);
            BufferedImage out = new BufferedImage(width, height, BufferedImage.TYPE_INT_RGB);
            Graphics2D g = out.createGraphics();
            for (long ty = Math.floorDiv(top, size); ty * size < top + height; ty++)
                for (long tx = Math.floorDiv(left, size); tx * size < left + width; tx++) {
                    RendererJob job = new RendererJob(
                        new Tile((int) tx, (int) ty, zoom, size), map, future, model, 1f, false, false);
                    TileBitmap tile = renderer.executeJob(job);
                    if (tile == null) throw new IllegalStateException("no tile " + job.tile);
                    g.drawImage(AwtGraphicFactory.getBitmap(tile),
                        (int) (tx * size - left), (int) (ty * size - top), null);
                }
            g.dispose();
            ImageIO.write(out, "png", new File(a[9] + "-z" + zoom + ".png"));
        }
        System.exit(0);
    }
}
