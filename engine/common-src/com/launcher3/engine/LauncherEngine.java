package com.launcher3.engine;

import android.content.Context;
import android.view.View;

import com.android.launcher3.CellLayout;
import com.android.launcher3.DeviceProfile;
import com.android.launcher3.LauncherSettings.Favorites;
import com.android.launcher3.celllayout.CellPosMapper;
import com.android.launcher3.celllayout.CellPosMapper.CellPos;
import com.android.launcher3.celllayout.ItemConfiguration;
import com.android.launcher3.folder.FolderGridOrganizer;
import com.android.launcher3.model.data.FolderInfo;
import com.android.launcher3.model.data.ItemInfo;
import com.android.launcher3.util.CellAndSpan;
import com.android.launcher3.util.IntArray;
import com.android.launcher3.util.LabelComparator;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Facade exposing AOSP Launcher3's authentic Java/Kotlin engine
 * (GridOccupancy, ReorderAlgorithm, ViewCluster, FolderGridOrganizer,
 * CellPosMapper, IntArray, LabelComparator) to Flutter via JSON-RPC.
 */
public class LauncherEngine {
    private final Context mContext;
    private DeviceProfile mDeviceProfile;
    private CellPosMapper mCellPosMapper;
    private final IntArray mScreenOrder = new IntArray();
    private final Map<Integer, CellLayout> mScreens = new LinkedHashMap<>();
    private final Map<Integer, ItemInfo> mItemsById = new LinkedHashMap<>();
    private final List<ItemInfo> mHotseatItems = new ArrayList<>();
    private final LabelComparator mLabelComparator = new LabelComparator();

    private int mCellWidth = 96;
    private int mCellHeight = 110;
    private int mBorderSpaceX = 8;
    private int mBorderSpaceY = 8;
    private int mNextItemId = 1;
    private int mNextScreenId = 0;

    public LauncherEngine(Context context) {
        mContext = context;
        initGrid(4, 5, 96, 110, 4);
        seedDefaultWorkspace();
    }

    public synchronized void initGrid(
            int countX, int countY, int cellWidth, int cellHeight, int hotseatCount) {
        int safeX = Math.max(2, countX);
        int safeY = Math.max(2, countY);
        mCellWidth = Math.max(24, cellWidth);
        mCellHeight = Math.max(24, cellHeight);
        mDeviceProfile = new DeviceProfile(safeX, safeY, 4, 4, Math.max(2, hotseatCount));
        mCellPosMapper = new CellPosMapper(false, mDeviceProfile.numShownHotseatIcons);

        if (mScreenOrder.isEmpty()) {
            int firstScreen = mNextScreenId++;
            mScreenOrder.add(firstScreen);
            mScreens.put(firstScreen, createCellLayout(safeX, safeY));
        } else {
            // Rebuild screens preserving existing items that still fit.
            List<ItemInfo> desktopItems = new ArrayList<>();
            for (ItemInfo item : mItemsById.values()) {
                if (item.container == Favorites.CONTAINER_DESKTOP) {
                    desktopItems.add(item);
                }
            }
            mScreens.clear();
            for (int i = 0; i < mScreenOrder.size(); i++) {
                mScreens.put(mScreenOrder.get(i), createCellLayout(safeX, safeY));
            }
            for (ItemInfo item : desktopItems) {
                CellLayout layout = mScreens.get(item.screenId);
                if (layout == null) {
                    item.screenId = mScreenOrder.get(0);
                    layout = mScreens.get(item.screenId);
                }
                item.spanX = Math.min(item.spanX, safeX);
                item.spanY = Math.min(item.spanY, safeY);
                if (!layout.getOccupied().isRegionVacant(
                        item.cellX, item.cellY, item.spanX, item.spanY)) {
                    int[] vacant = new int[2];
                    if (layout.findCellForSpan(vacant, item.spanX, item.spanY)) {
                        item.cellX = vacant[0];
                        item.cellY = vacant[1];
                    } else {
                        int extraScreen = addScreenInternal();
                        layout = mScreens.get(extraScreen);
                        item.screenId = extraScreen;
                        item.cellX = 0;
                        item.cellY = 0;
                    }
                }
                layout.addChild(item);
            }
        }
    }

    private CellLayout createCellLayout(int countX, int countY) {
        return new CellLayout(
                mContext, countX, countY, mCellWidth, mCellHeight, mBorderSpaceX, mBorderSpaceY);
    }

    private void seedDefaultWorkspace() {
        // Page 0: Website widgets + starter shortcuts placed via AOSP GridOccupancy
        ItemInfo weatherWidget = new ItemInfo();
        weatherWidget.title = "Google Weather";
        weatherWidget.itemType = Favorites.ITEM_TYPE_CUSTOM_APPWIDGET;
        weatherWidget.url = "https://www.google.com/search?q=weather";
        weatherWidget.colorValue = 0xFF3B82F6;
        weatherWidget.spanX = 4;
        weatherWidget.spanY = 1;
        weatherWidget.minSpanX = 2;
        weatherWidget.minSpanY = 1;
        addDesktopItem(weatherWidget, 0, 0, 0);

        ItemInfo newsWidget = new ItemInfo();
        newsWidget.title = "Hacker News";
        newsWidget.itemType = Favorites.ITEM_TYPE_CUSTOM_APPWIDGET;
        newsWidget.url = "https://news.ycombinator.com";
        newsWidget.colorValue = 0xFFFF6600;
        newsWidget.spanX = 2;
        newsWidget.spanY = 2;
        newsWidget.minSpanX = 2;
        newsWidget.minSpanY = 1;
        addDesktopItem(newsWidget, 0, 0, 1);

        addWebShortcut("Google", "https://www.google.com", 0xFF4285F4, 0, 2, 1);
        addWebShortcut("YouTube", "https://www.youtube.com", 0xFFFF0000, 0, 3, 1);
        addWebShortcut("GitHub", "https://github.com", 0xFF6E5494, 0, 2, 2);
        addWebShortcut("Flutter", "https://flutter.dev", 0xFF02569B, 0, 3, 2);

        // Starter folder organized by AOSP FolderGridOrganizer
        FolderInfo devFolder = new FolderInfo();
        devFolder.title = "Web Tools";
        devFolder.colorValue = 0xFF0EA5E9;
        addDesktopItem(devFolder, 0, 0, 3);
        addChildToFolderInternal(devFolder, makeWebShortcut("MDN", "https://developer.mozilla.org", 0xFF1D4ED8));
        addChildToFolderInternal(devFolder, makeWebShortcut("pub.dev", "https://pub.dev", 0xFF0284C7));
        addChildToFolderInternal(devFolder, makeWebShortcut("AOSP", "https://cs.android.com", 0xFF16A34A));

        // Hotseat dock mapped via AOSP CellPosMapper
        addHotseatWebShortcut("Web", "https://www.google.com", 0xFF2563EB, 0);
        addHotseatWebShortcut("Gmail", "https://mail.google.com", 0xFFEA4335, 1);
        addHotseatWebShortcut("Docs", "https://docs.google.com", 0xFF0F9D58, 2);
    }

    private ItemInfo makeWebShortcut(String title, String url, int colorValue) {
        ItemInfo info = new ItemInfo();
        info.title = title;
        info.url = url;
        info.itemType = Favorites.ITEM_TYPE_DEEP_SHORTCUT;
        info.colorValue = colorValue;
        info.spanX = 1;
        info.spanY = 1;
        return info;
    }

    private void addWebShortcut(
            String title, String url, int colorValue, int screenId, int cellX, int cellY) {
        addDesktopItem(makeWebShortcut(title, url, colorValue), screenId, cellX, cellY);
    }

    private void addHotseatWebShortcut(String title, String url, int colorValue, int slotX) {
        ItemInfo item = makeWebShortcut(title, url, colorValue);
        item.id = mNextItemId++;
        item.container = Favorites.CONTAINER_HOTSEAT;
        CellPos mapped = mCellPosMapper.mapPresenterToModel(
                slotX, 0, slotX, Favorites.CONTAINER_HOTSEAT);
        item.cellX = mapped.cellX;
        item.cellY = mapped.cellY;
        item.screenId = mapped.screenId;
        item.rank = mapped.screenId;
        mHotseatItems.add(item);
        mItemsById.put(item.id, item);
    }

    public synchronized ItemInfo addDesktopItem(
            ItemInfo item, int preferredScreenId, int preferredCellX, int preferredCellY) {
        if (item.id == ItemInfo.NO_ID) {
            item.id = mNextItemId++;
        }
        item.container = Favorites.CONTAINER_DESKTOP;
        item.spanX = Math.max(1, Math.min(item.spanX, mDeviceProfile.numColumns));
        item.spanY = Math.max(1, Math.min(item.spanY, mDeviceProfile.numRows));
        item.minSpanX = Math.max(1, Math.min(item.minSpanX, item.spanX));
        item.minSpanY = Math.max(1, Math.min(item.minSpanY, item.spanY));

        int targetScreenId = mScreens.containsKey(preferredScreenId)
                ? preferredScreenId
                : mScreenOrder.get(0);
        CellLayout layout = mScreens.get(targetScreenId);

        if (preferredCellX >= 0 && preferredCellY >= 0
                && layout.getOccupied().isRegionVacant(
                        preferredCellX, preferredCellY, item.spanX, item.spanY)) {
            item.screenId = targetScreenId;
            item.cellX = preferredCellX;
            item.cellY = preferredCellY;
            layout.addChild(item);
            mItemsById.put(item.id, item);
            return item;
        }

        // Try vacant cell on preferred screen first, then remaining screens, else allocate new screen.
        int[] vacant = new int[2];
        if (layout.findCellForSpan(vacant, item.spanX, item.spanY)) {
            item.screenId = targetScreenId;
            item.cellX = vacant[0];
            item.cellY = vacant[1];
            layout.addChild(item);
            mItemsById.put(item.id, item);
            return item;
        }

        for (int i = 0; i < mScreenOrder.size(); i++) {
            int sid = mScreenOrder.get(i);
            CellLayout candidate = mScreens.get(sid);
            if (candidate.findCellForSpan(vacant, item.spanX, item.spanY)) {
                item.screenId = sid;
                item.cellX = vacant[0];
                item.cellY = vacant[1];
                candidate.addChild(item);
                mItemsById.put(item.id, item);
                return item;
            }
        }

        int newScreenId = addScreenInternal();
        CellLayout newLayout = mScreens.get(newScreenId);
        item.screenId = newScreenId;
        item.cellX = 0;
        item.cellY = 0;
        newLayout.addChild(item);
        mItemsById.put(item.id, item);
        return item;
    }

    private int addScreenInternal() {
        int screenId = mNextScreenId++;
        mScreenOrder.add(screenId);
        mScreens.put(screenId, createCellLayout(mDeviceProfile.numColumns, mDeviceProfile.numRows));
        return screenId;
    }

    public synchronized boolean removeItem(int itemId) {
        ItemInfo item = mItemsById.remove(itemId);
        if (item == null) {
            return false;
        }
        if (item.container == Favorites.CONTAINER_DESKTOP) {
            CellLayout layout = mScreens.get(item.screenId);
            if (layout != null) {
                layout.removeChildByItemId(itemId);
            }
            if (item instanceof FolderInfo) {
                for (ItemInfo child : ((FolderInfo) item).getContents()) {
                    mItemsById.remove(child.id);
                }
            }
            return true;
        }
        if (item.container == Favorites.CONTAINER_HOTSEAT) {
            return mHotseatItems.remove(item);
        }
        ItemInfo parent = mItemsById.get(item.container);
        if (parent instanceof FolderInfo) {
            FolderInfo folder = (FolderInfo) parent;
            boolean removed = folder.remove(item);
            organizeFolder(folder);
            return removed;
        }
        return false;
    }

    public synchronized Map<String, Object> previewReorder(
            int itemId, int targetScreenId, int pixelX, int pixelY) {
        ItemInfo item = mItemsById.get(itemId);
        CellLayout targetLayout = mScreens.get(targetScreenId);
        if (item == null || targetLayout == null) {
            return errorResponse("Invalid itemId or targetScreenId");
        }

        View dragView = (item.screenId == targetScreenId) ? targetLayout.getViewByItemId(itemId) : null;
        ItemConfiguration solution = targetLayout.calculateReorder(
                pixelX, pixelY, item.minSpanX, item.minSpanY, item.spanX, item.spanY, dragView);

        Map<String, Object> response = new LinkedHashMap<>();
        if (solution == null || !solution.isSolution) {
            response.put("ok", true);
            response.put("isSolution", false);
            return response;
        }

        response.put("ok", true);
        response.put("isSolution", true);
        response.put("targetCellX", solution.cellX);
        response.put("targetCellY", solution.cellY);
        response.put("targetSpanX", solution.spanX);
        response.put("targetSpanY", solution.spanY);

        List<Map<String, Object>> placements = new ArrayList<>();
        for (Map.Entry<View, CellAndSpan> entry : solution.map.entrySet()) {
            View v = entry.getKey();
            if (v == dragView || !(v.getTag() instanceof ItemInfo)) {
                continue;
            }
            ItemInfo childInfo = (ItemInfo) v.getTag();
            CellAndSpan cs = entry.getValue();
            Map<String, Object> p = new LinkedHashMap<>();
            p.put("id", childInfo.id);
            p.put("cellX", cs.cellX);
            p.put("cellY", cs.cellY);
            p.put("spanX", cs.spanX);
            p.put("spanY", cs.spanY);
            placements.add(p);
        }
        Map<String, Object> draggedPlacement = new LinkedHashMap<>();
        draggedPlacement.put("id", item.id);
        draggedPlacement.put("cellX", solution.cellX);
        draggedPlacement.put("cellY", solution.cellY);
        draggedPlacement.put("spanX", solution.spanX);
        draggedPlacement.put("spanY", solution.spanY);
        placements.add(draggedPlacement);

        response.put("placements", placements);
        return response;
    }

    public synchronized Map<String, Object> commitReorder(
            int itemId, int targetScreenId, int pixelX, int pixelY) {
        ItemInfo item = mItemsById.get(itemId);
        CellLayout targetLayout = mScreens.get(targetScreenId);
        if (item == null || targetLayout == null) {
            return errorResponse("Invalid itemId or targetScreenId");
        }

        int previousScreenId = item.screenId;
        CellLayout sourceLayout = mScreens.get(previousScreenId);
        boolean sameScreen = (previousScreenId == targetScreenId)
                && item.container == Favorites.CONTAINER_DESKTOP;
        View dragView = sameScreen ? targetLayout.getViewByItemId(itemId) : null;

        ItemConfiguration solution = targetLayout.calculateReorder(
                pixelX, pixelY, item.minSpanX, item.minSpanY, item.spanX, item.spanY, dragView);
        if (solution == null || !solution.isSolution) {
            Map<String, Object> state = getStateMap();
            state.put("committed", false);
            return state;
        }

        if (!sameScreen) {
            if (item.container == Favorites.CONTAINER_DESKTOP && sourceLayout != null) {
                sourceLayout.removeChildByItemId(itemId);
            } else if (item.container == Favorites.CONTAINER_HOTSEAT) {
                mHotseatItems.remove(item);
            }
            item.container = Favorites.CONTAINER_DESKTOP;
            item.screenId = targetScreenId;
            item.cellX = solution.cellX;
            item.cellY = solution.cellY;
            item.spanX = solution.spanX;
            item.spanY = solution.spanY;
            dragView = targetLayout.addChild(item);
        }

        targetLayout.applySolution(solution, dragView);
        Map<String, Object> state = getStateMap();
        state.put("committed", true);
        return state;
    }

    public synchronized Map<String, Object> resizeItem(int itemId, int newSpanX, int newSpanY) {
        ItemInfo item = mItemsById.get(itemId);
        if (item == null || item.container != Favorites.CONTAINER_DESKTOP) {
            return errorResponse("Item not found on desktop");
        }
        CellLayout layout = mScreens.get(item.screenId);
        View dragView = layout != null ? layout.getViewByItemId(itemId) : null;
        if (layout == null || dragView == null) {
            return errorResponse("View missing in CellLayout");
        }

        int clampedX = Math.max(item.minSpanX, Math.min(newSpanX, mDeviceProfile.numColumns));
        int clampedY = Math.max(item.minSpanY, Math.min(newSpanY, mDeviceProfile.numRows));

        int[] center = new int[2];
        layout.regionToCenterPoint(item.cellX, item.cellY, clampedX, clampedY, center);
        ItemConfiguration solution = layout.findReorderSolution(
                center[0], center[1], clampedX, clampedY, clampedX, clampedY, dragView, true);

        if (solution != null && solution.isSolution) {
            layout.applySolution(solution, dragView);
            Map<String, Object> state = getStateMap();
            state.put("resized", true);
            return state;
        }
        Map<String, Object> state = getStateMap();
        state.put("resized", false);
        return state;
    }

    public synchronized FolderInfo createFolder(
            String title, int targetItemId, int draggedItemId) {
        ItemInfo target = mItemsById.get(targetItemId);
        ItemInfo dragged = mItemsById.get(draggedItemId);
        if (target == null || dragged == null || targetItemId == draggedItemId) {
            return null;
        }

        int screenId = target.screenId;
        int cellX = target.cellX;
        int cellY = target.cellY;
        int container = target.container;

        detachFromParent(target);
        detachFromParent(dragged);

        FolderInfo folder = new FolderInfo();
        folder.id = mNextItemId++;
        folder.title = (title == null || title.trim().isEmpty()) ? "Folder" : title.trim();
        folder.colorValue = target.colorValue;
        folder.container = container;
        folder.screenId = screenId;
        folder.cellX = cellX;
        folder.cellY = cellY;

        if (container == Favorites.CONTAINER_DESKTOP) {
            CellLayout layout = mScreens.get(screenId);
            if (layout != null) {
                layout.addChild(folder);
            }
        } else if (container == Favorites.CONTAINER_HOTSEAT) {
            mHotseatItems.add(folder);
        }
        mItemsById.put(folder.id, folder);

        addChildToFolderInternal(folder, target);
        addChildToFolderInternal(folder, dragged);
        return folder;
    }

    public synchronized FolderInfo createEmptyFolder(String title, int screenId) {
        FolderInfo folder = new FolderInfo();
        folder.title = (title == null || title.trim().isEmpty()) ? "Folder" : title.trim();
        folder.colorValue = 0xFF6366F1;
        addDesktopItem(folder, screenId, -1, -1);
        return folder;
    }

    public synchronized boolean addToFolder(int folderId, ItemInfo child) {
        ItemInfo maybeFolder = mItemsById.get(folderId);
        if (!(maybeFolder instanceof FolderInfo)) {
            return false;
        }
        FolderInfo folder = (FolderInfo) maybeFolder;
        if (child.id != ItemInfo.NO_ID && mItemsById.containsKey(child.id)) {
            detachFromParent(child);
        }
        addChildToFolderInternal(folder, child);
        return true;
    }

    private void detachFromParent(ItemInfo item) {
        if (item.container == Favorites.CONTAINER_DESKTOP) {
            CellLayout layout = mScreens.get(item.screenId);
            if (layout != null) {
                layout.removeChildByItemId(item.id);
            }
        } else if (item.container == Favorites.CONTAINER_HOTSEAT) {
            mHotseatItems.remove(item);
        } else {
            ItemInfo parent = mItemsById.get(item.container);
            if (parent instanceof FolderInfo) {
                ((FolderInfo) parent).remove(item);
                organizeFolder((FolderInfo) parent);
            }
        }
    }

    private void addChildToFolderInternal(FolderInfo folder, ItemInfo child) {
        if (child.id == ItemInfo.NO_ID) {
            child.id = mNextItemId++;
        }
        folder.add(child);
        mItemsById.put(child.id, child);
        organizeFolder(folder);
    }

    private void organizeFolder(FolderInfo folder) {
        FolderGridOrganizer organizer =
                FolderGridOrganizer.createFolderGridOrganizer(mDeviceProfile);
        organizer.setFolderInfo(folder);
        List<ItemInfo> contents = folder.getContents();
        for (int i = 0; i < contents.size(); i++) {
            organizer.updateRankAndPos(contents.get(i), i);
        }
    }

    public synchronized boolean setBadgeCount(int itemId, int badgeCount) {
        ItemInfo item = mItemsById.get(itemId);
        if (item == null) {
            return false;
        }
        item.badgeCount = Math.max(0, badgeCount);
        return true;
    }

    public synchronized String handleJsonRpc(String requestJson) {
        try {
            Map<String, Object> req = SimpleJson.parseObject(requestJson);
            String method = stringArg(req, "method", "");
            switch (method) {
                case "ping": {
                    Map<String, Object> res = new LinkedHashMap<>();
                    res.put("ok", true);
                    res.put("engine", "AOSP-Launcher3");
                    return SimpleJson.stringify(res);
                }
                case "initGrid": {
                    initGrid(
                            intArg(req, "countX", 4),
                            intArg(req, "countY", 5),
                            intArg(req, "cellWidth", 96),
                            intArg(req, "cellHeight", 110),
                            intArg(req, "hotseatCount", 4));
                    return SimpleJson.stringify(getStateMap());
                }
                case "getState": {
                    return SimpleJson.stringify(getStateMap());
                }
                case "addItem": {
                    ItemInfo item = itemFromRequest(req);
                    int screenId = intArg(req, "screenId", mScreenOrder.get(0));
                    int cellX = intArg(req, "cellX", -1);
                    int cellY = intArg(req, "cellY", -1);
                    ItemInfo added = addDesktopItem(item, screenId, cellX, cellY);
                    Map<String, Object> state = getStateMap();
                    state.put("addedItemId", added.id);
                    return SimpleJson.stringify(state);
                }
                case "removeItem": {
                    int itemId = intArg(req, "itemId", -1);
                    boolean removed = removeItem(itemId);
                    Map<String, Object> state = getStateMap();
                    state.put("removed", removed);
                    return SimpleJson.stringify(state);
                }
                case "previewReorder": {
                    return SimpleJson.stringify(previewReorder(
                            intArg(req, "itemId", -1),
                            intArg(req, "targetScreenId", mScreenOrder.get(0)),
                            intArg(req, "pixelX", 0),
                            intArg(req, "pixelY", 0)));
                }
                case "commitReorder": {
                    return SimpleJson.stringify(commitReorder(
                            intArg(req, "itemId", -1),
                            intArg(req, "targetScreenId", mScreenOrder.get(0)),
                            intArg(req, "pixelX", 0),
                            intArg(req, "pixelY", 0)));
                }
                case "resizeItem": {
                    return SimpleJson.stringify(resizeItem(
                            intArg(req, "itemId", -1),
                            intArg(req, "spanX", 1),
                            intArg(req, "spanY", 1)));
                }
                case "createFolder": {
                    String title = stringArg(req, "title", "Folder");
                    int targetId = intArg(req, "targetItemId", -1);
                    int draggedId = intArg(req, "draggedItemId", -1);
                    FolderInfo folder;
                    if (targetId >= 0 && draggedId >= 0) {
                        folder = createFolder(title, targetId, draggedId);
                    } else {
                        folder = createEmptyFolder(
                                title, intArg(req, "screenId", mScreenOrder.get(0)));
                    }
                    Map<String, Object> state = getStateMap();
                    state.put("folderId", folder != null ? folder.id : -1);
                    return SimpleJson.stringify(state);
                }
                case "addToFolder": {
                    int folderId = intArg(req, "folderId", -1);
                    int existingId = intArg(req, "itemId", -1);
                    ItemInfo child = existingId >= 0 ? mItemsById.get(existingId) : itemFromRequest(req);
                    boolean ok = child != null && addToFolder(folderId, child);
                    Map<String, Object> state = getStateMap();
                    state.put("addedToFolder", ok);
                    return SimpleJson.stringify(state);
                }
                case "addScreen": {
                    int newScreenId = addScreenInternal();
                    Map<String, Object> state = getStateMap();
                    state.put("addedScreenId", newScreenId);
                    return SimpleJson.stringify(state);
                }
                case "setBadgeCount": {
                    boolean updated = setBadgeCount(
                            intArg(req, "itemId", -1),
                            intArg(req, "badgeCount", 0));
                    Map<String, Object> state = getStateMap();
                    state.put("badgeUpdated", updated);
                    return SimpleJson.stringify(state);
                }
                case "sortLabels": {
                    @SuppressWarnings("unchecked")
                    List<Object> rawLabels = req.get("labels") instanceof List
                            ? (List<Object>) req.get("labels")
                            : Collections.emptyList();
                    List<String> sorted = new ArrayList<>();
                    for (Object o : rawLabels) {
                        sorted.add(String.valueOf(o));
                    }
                    sorted.sort(mLabelComparator);
                    Map<String, Object> res = new LinkedHashMap<>();
                    res.put("ok", true);
                    res.put("labels", sorted);
                    return SimpleJson.stringify(res);
                }
                default:
                    return SimpleJson.stringify(errorResponse("Unknown method: " + method));
            }
        } catch (Exception e) {
            return SimpleJson.stringify(errorResponse(e.getMessage() != null ? e.getMessage() : e.toString()));
        }
    }

    public synchronized String getStateJson() {
        return SimpleJson.stringify(getStateMap());
    }

    public synchronized Map<String, Object> getStateMap() {
        Map<String, Object> state = new LinkedHashMap<>();
        state.put("ok", true);
        state.put("engine", "AOSP-Launcher3");
        state.put("countX", mDeviceProfile.numColumns);
        state.put("countY", mDeviceProfile.numRows);
        state.put("cellWidth", mCellWidth);
        state.put("cellHeight", mCellHeight);
        state.put("screenOrder", mScreenOrder.toArray());

        List<Map<String, Object>> desktopList = new ArrayList<>();
        for (int i = 0; i < mScreenOrder.size(); i++) {
            int screenId = mScreenOrder.get(i);
            CellLayout layout = mScreens.get(screenId);
            if (layout == null) continue;
            for (View child : layout.getChildren()) {
                if (child.getTag() instanceof ItemInfo) {
                    desktopList.add(itemToMap((ItemInfo) child.getTag()));
                }
            }
        }
        state.put("items", desktopList);

        List<Map<String, Object>> hotseatList = new ArrayList<>();
        for (ItemInfo item : mHotseatItems) {
            hotseatList.add(itemToMap(item));
        }
        state.put("hotseatItems", hotseatList);
        return state;
    }

    private Map<String, Object> itemToMap(ItemInfo item) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", item.id);
        m.put("itemType", item.itemType);
        m.put("container", item.container);
        m.put("screenId", item.screenId);
        m.put("cellX", item.cellX);
        m.put("cellY", item.cellY);
        m.put("spanX", item.spanX);
        m.put("spanY", item.spanY);
        m.put("minSpanX", item.minSpanX);
        m.put("minSpanY", item.minSpanY);
        m.put("rank", item.rank);
        m.put("title", item.title != null ? item.title.toString() : "");
        m.put("packageName", item.packageName);
        m.put("url", item.url);
        m.put("iconBase64", item.iconBase64);
        m.put("colorValue", item.colorValue);
        m.put("badgeCount", item.badgeCount);

        if (item instanceof FolderInfo) {
            FolderInfo folder = (FolderInfo) item;
            FolderGridOrganizer organizer =
                    FolderGridOrganizer.createFolderGridOrganizer(mDeviceProfile);
            organizer.setFolderInfo(folder);
            m.put("folderCountX", organizer.getCountX());
            m.put("folderCountY", organizer.getCountY());

            List<Map<String, Object>> children = new ArrayList<>();
            for (ItemInfo child : folder.getContents()) {
                children.add(itemToMap(child));
            }
            m.put("folderItems", children);

            ArrayList<ItemInfo> preview = organizer.previewItemsForPage(0, folder.getContents());
            List<Integer> previewIds = new ArrayList<>();
            for (ItemInfo p : preview) {
                previewIds.add(p.id);
            }
            m.put("previewItemIds", previewIds);
        }
        return m;
    }

    private ItemInfo itemFromRequest(Map<String, Object> req) {
        int itemType = intArg(req, "itemType", Favorites.ITEM_TYPE_DEEP_SHORTCUT);
        ItemInfo info = (itemType == Favorites.ITEM_TYPE_FOLDER) ? new FolderInfo() : new ItemInfo();
        info.itemType = itemType;
        info.title = stringArg(req, "title", "Untitled");
        info.packageName = nullableStringArg(req, "packageName");
        info.url = nullableStringArg(req, "url");
        info.iconBase64 = nullableStringArg(req, "iconBase64");
        info.colorValue = intArg(req, "colorValue", 0xFF4285F4);
        info.spanX = intArg(req, "spanX", 1);
        info.spanY = intArg(req, "spanY", 1);
        info.minSpanX = intArg(req, "minSpanX", 1);
        info.minSpanY = intArg(req, "minSpanY", 1);
        info.badgeCount = intArg(req, "badgeCount", 0);
        return info;
    }

    private static Map<String, Object> errorResponse(String message) {
        Map<String, Object> err = new LinkedHashMap<>();
        err.put("ok", false);
        err.put("error", message);
        return err;
    }

    private static int intArg(Map<String, Object> map, String key, int defaultValue) {
        Object v = map.get(key);
        if (v instanceof Number) {
            return ((Number) v).intValue();
        }
        if (v instanceof String) {
            try {
                return Integer.parseInt((String) v);
            } catch (NumberFormatException ignored) {
            }
        }
        return defaultValue;
    }

    private static String stringArg(Map<String, Object> map, String key, String defaultValue) {
        Object v = map.get(key);
        return v != null ? String.valueOf(v) : defaultValue;
    }

    private static String nullableStringArg(Map<String, Object> map, String key) {
        Object v = map.get(key);
        return v != null ? String.valueOf(v) : null;
    }
}
