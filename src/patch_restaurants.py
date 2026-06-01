"""
回填现有餐厅数据：通过高德 API 补充坐标、人均消费、标签、电话、照片等字段
用法: python -m src.patch_restaurants
"""
import asyncio
import json
import re
import httpx
from tortoise import Tortoise
from src.model import Restaurant
from src.setting import TORTOISE_ORM, AMAP_KEY


async def search_amap(client, name, city):
    """搜索高德 POI，优先同城，失败则不限城市"""
    for city_filter in [city, ""]:
        resp = await client.get("https://restapi.amap.com/v3/place/text", params={
            "key": AMAP_KEY,
            "keywords": name,
            "city": city_filter,
            "types": "餐饮服务",
            "offset": 5,
            "page": 1,
            "extensions": "all",
        })
        data = resp.json()
        if data.get("status") == "1":
            pois = data.get("pois") or []
            if pois:
                return pois
    return []


def best_match(name, pois):
    """找到最佳匹配的 POI"""
    if not pois:
        return None
    # 精确同名
    for p in pois:
        if p.get("name", "") == name:
            return p
    # 包含关系
    for p in pois:
        pname = p.get("name", "")
        if name in pname or pname in name:
            return p
    return pois[0]


def clean_name(name):
    """去掉括号后缀用于更宽松的搜索"""
    return re.sub(r'[（(][^)）]*[)）]', '', name).strip()


async def patch_restaurants():
    await Tortoise.init(config=TORTOISE_ORM)

    # 确保新列存在
    conn = Tortoise.get_connection("default")
    new_cols = [
        ("cost", "VARCHAR(50)"),
        ("tag", "VARCHAR(500)"),
        ("open_time", "TEXT"),
        ("tel", "VARCHAR(50)"),
        ("photos", "TEXT"),
        ("business_area", "VARCHAR(100)"),
    ]
    for col_name, col_type in new_cols:
        try:
            await conn.execute_query(f"ALTER TABLE restaurant ADD COLUMN {col_name} {col_type} NULL")
        except Exception:
            pass

    # 查找所有缺少富化字段的餐厅
    restaurants = await Restaurant.filter(cost__isnull=True).all()
    print(f"找到 {len(restaurants)} 个缺少富化字段的餐厅")

    updated = 0
    async with httpx.AsyncClient(timeout=15.0) as client:
        for i, r in enumerate(restaurants):
            if (i + 1) % 50 == 0:
                print(f"  进度: {i + 1}/{len(restaurants)} (已更新 {updated})")

            try:
                # 先用原名搜索
                pois = await search_amap(client, r.name, r.city or "")
                match = best_match(r.name, pois)

                # 如果失败，尝试去掉括号后缀
                if not match:
                    cleaned = clean_name(r.name)
                    if cleaned != r.name:
                        pois = await search_amap(client, cleaned, r.city or "")
                        match = best_match(cleaned, pois)

                if not match:
                    continue

                loc = match.get("location", "")
                lat = lng = None
                if loc and "," in loc:
                    parts = loc.split(",")
                    lat, lng = float(parts[1]), float(parts[0])

                biz = match.get("biz_ext", {})
                cost = biz.get("cost") or None
                open_time = biz.get("opentime2") or biz.get("opentime") or None
                try:
                    new_rating = float(biz.get("rating")) if biz.get("rating") else None
                except (ValueError, TypeError):
                    new_rating = None

                tag = (match.get("tag") or "")[:500] or None
                tel = match.get("tel") or None
                business_area = match.get("business_area") or None

                photos = match.get("photos", [])
                photos_json = json.dumps([p.get("url", "") for p in photos[:3]], ensure_ascii=False) if photos else None

                update_fields = {}
                if lat is not None and lng is not None:
                    update_fields["latitude"] = lat
                    update_fields["longitude"] = lng
                if cost:
                    update_fields["cost"] = cost
                if open_time:
                    update_fields["open_time"] = open_time
                if new_rating and (r.rating is None or r.rating == 0.0):
                    update_fields["rating"] = new_rating
                if tag:
                    update_fields["tag"] = tag
                if tel:
                    update_fields["tel"] = tel
                if photos_json:
                    update_fields["photos"] = photos_json
                if business_area:
                    update_fields["business_area"] = business_area

                if update_fields:
                    await Restaurant.filter(id=r.id).update(**update_fields)
                    updated += 1

                await asyncio.sleep(0.06)

            except Exception as e:
                print(f"  错误 {r.name}: {e}")
                continue

    print(f"完成: 更新了 {updated} 个餐厅")
    await Tortoise.close_connections()


if __name__ == "__main__":
    asyncio.run(patch_restaurants())
