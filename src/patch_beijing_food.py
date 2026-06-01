"""
北京餐厅专项：大量导入 + 补全详细信息
用法: python -m src.patch_beijing_food
"""
import asyncio
import json
import re
import httpx
from tortoise import Tortoise
from src.model import Restaurant
from src.setting import TORTOISE_ORM, AMAP_KEY


def parse_location(poi):
    loc = poi.get("location", "")
    if loc and "," in loc:
        parts = loc.split(",")
        return float(parts[1]), float(parts[0])
    return None, None


def extract_fields(poi):
    biz = poi.get("biz_ext", {})
    lat, lng = parse_location(poi)
    try:
        rating = float(biz.get("rating")) if biz.get("rating") else None
    except (ValueError, TypeError):
        rating = None
    photos = poi.get("photos", [])
    return {
        "name": poi.get("name", ""),
        "address": (poi.get("address", "") or "")[:255],
        "latitude": lat,
        "longitude": lng,
        "rating": rating or 0.0,
        "cost": biz.get("cost") or None,
        "tag": (poi.get("tag") or "")[:500] or None,
        "open_time": biz.get("opentime2") or biz.get("opentime") or None,
        "tel": poi.get("tel") or None,
        "photos": json.dumps([p.get("url", "") for p in photos[:3]], ensure_ascii=False) if photos else None,
        "business_area": poi.get("business_area") or None,
    }


async def import_beijing():
    await Tortoise.init(config=TORTOISE_ORM)

    async with httpx.AsyncClient(timeout=15.0) as client:
        # ===== 第一步：大量导入北京餐厅 =====
        print("===== 第一步：从高德拉取更多北京餐厅 =====")
        existing_names = set()
        existing = await Restaurant.filter(city="北京").all()
        for r in existing:
            existing_names.add(r.name)

        fetched = 0
        for page in range(1, 9):  # 最多 8 页 × 25 = 200 条
            resp = await client.get("https://restapi.amap.com/v3/place/text", params={
                "key": AMAP_KEY, "keywords": "美食", "city": "北京",
                "types": "餐饮服务", "offset": 25, "page": page, "extensions": "all",
            })
            data = resp.json()
            if data.get("status") != "1":
                break
            pois = data.get("pois") or []
            if not pois:
                break

            for poi in pois:
                fields = extract_fields(poi)
                name = fields["name"]
                if not name or len(name) < 2:
                    continue
                if name in existing_names:
                    continue
                try:
                    await Restaurant.create(city="北京", **fields)
                    existing_names.add(name)
                    fetched += 1
                except Exception:
                    pass

            print(f"  第{page}页: 累计导入 {fetched} 家")
            await asyncio.sleep(0.15)

        print(f"  北京新导入: {fetched} 家")

        # ===== 第二步：补全现有北京餐厅的缺失字段 =====
        print("\n===== 第二步：补全北京餐厅缺失字段 =====")
        beijing_restaurants = await Restaurant.filter(city="北京", cost__isnull=True).all()
        print(f"  缺少详细信息的北京餐厅: {len(beijing_restaurants)} 家")

        updated = 0
        for i, r in enumerate(beijing_restaurants):
            if (i + 1) % 20 == 0:
                print(f"    进度: {i + 1}/{len(beijing_restaurants)} (已更新 {updated})")

            try:
                # 搜索高德
                pois = []
                for city_filter in ["北京", ""]:
                    resp = await client.get("https://restapi.amap.com/v3/place/text", params={
                        "key": AMAP_KEY, "keywords": r.name, "city": city_filter,
                        "types": "餐饮服务", "offset": 5, "page": 1, "extensions": "all",
                    })
                    d = resp.json()
                    if d.get("status") == "1":
                        pois = d.get("pois") or []
                        if pois:
                            break

                if not pois:
                    # 去掉括号后缀重试
                    cleaned = re.sub(r'[（(][^)）]*[)）]', '', r.name).strip()
                    if cleaned != r.name:
                        for city_filter in ["北京", ""]:
                            resp = await client.get("https://restapi.amap.com/v3/place/text", params={
                                "key": AMAP_KEY, "keywords": cleaned, "city": city_filter,
                                "types": "餐饮服务", "offset": 5, "page": 1, "extensions": "all",
                            })
                            d = resp.json()
                            if d.get("status") == "1":
                                pois = d.get("pois") or []
                                if pois:
                                    break

                if not pois:
                    continue

                # 匹配最佳结果
                match = None
                for p in pois:
                    if p.get("name", "") == r.name:
                        match = p
                        break
                if not match:
                    for p in pois:
                        pn = p.get("name", "")
                        if r.name in pn or pn in r.name:
                            match = p
                            break
                if not match:
                    match = pois[0]

                fields = extract_fields(match)
                update_fields = {}
                if fields["latitude"] is not None and r.latitude is None:
                    update_fields["latitude"] = fields["latitude"]
                    update_fields["longitude"] = fields["longitude"]
                if fields["cost"]:
                    update_fields["cost"] = fields["cost"]
                if fields["tag"]:
                    update_fields["tag"] = fields["tag"]
                if fields["open_time"]:
                    update_fields["open_time"] = fields["open_time"]
                if fields["tel"]:
                    update_fields["tel"] = fields["tel"]
                if fields["photos"]:
                    update_fields["photos"] = fields["photos"]
                if fields["business_area"]:
                    update_fields["business_area"] = fields["business_area"]
                if fields["rating"] > 0 and (r.rating is None or r.rating == 0.0):
                    update_fields["rating"] = fields["rating"]
                if fields["address"] and not r.address:
                    update_fields["address"] = fields["address"]

                if update_fields:
                    await Restaurant.filter(id=r.id).update(**update_fields)
                    updated += 1

                await asyncio.sleep(0.06)

            except Exception as e:
                print(f"    错误 {r.name}: {e}")
                continue

        print(f"  北京补全: {updated} 家")

        # ===== 统计 =====
        total = await Restaurant.filter(city="北京").count()
        w_cost = await Restaurant.filter(city="北京", cost__not_isnull=True).count()
        print(f"\n===== 北京餐厅总结 =====")
        print(f"  总数: {total}")
        print(f"  有详细信息: {w_cost}")

    await Tortoise.close_connections()


if __name__ == "__main__":
    asyncio.run(import_beijing())
