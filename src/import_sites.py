"""
高德 POI 批量导入 — 景点（含介绍+评分）+ 餐馆（评分即可）
用法: python -m src.import_sites           → 导入景点
      python -m src.import_sites food       → 导入餐馆
      python -m src.import_sites all        → 全部导入
"""
import asyncio
import json
import httpx
from tortoise import Tortoise
from src.setting import TORTOISE_ORM, AMAP_KEY
from src.model import Site, Restaurant

CITIES = [
    "北京", "上海", "广州", "深圳",
    "成都", "重庆", "西安", "南京", "杭州", "苏州",
    "武汉", "长沙", "厦门", "青岛", "大连",
    "昆明", "大理", "丽江", "桂林", "三亚",
    "拉萨", "哈尔滨", "张家界", "洛阳", "黄山",
    "南宁", "贵阳", "南昌", "合肥", "济南", "沈阳",
]


async def fetch_pois(client: httpx.AsyncClient, city: str, keywords: str, types: str, pages: int = 3):
    """通用的高德 POI 搜索"""
    results = []
    for page in range(1, pages + 1):
        resp = await client.get("https://restapi.amap.com/v3/place/text", params={
            "key": AMAP_KEY,
            "keywords": keywords,
            "city": city,
            "types": types,
            "offset": 25,
            "page": page,
            "extensions": "all",
        })
        data = resp.json()
        if data.get("status") != "1":
            break
        pois = data.get("pois", [])
        if not pois:
            break
        results.extend(pois)
        if len(pois) < 25:
            break
        await asyncio.sleep(0.15)
    return results


def parse_location(poi: dict):
    """解析经纬度"""
    loc = poi.get("location", "")
    if loc and "," in loc:
        parts = loc.split(",")
        return float(parts[1]), float(parts[0])
    return None, None


def parse_rating(poi: dict) -> float | None:
    """解析评分"""
    biz = poi.get("biz_ext", {})
    r = biz.get("rating")
    if r:
        try:
            return float(r)
        except (ValueError, TypeError):
            pass
    return None


async def import_sites():
    """导入景点（带介绍和评分）"""
    await Tortoise.init(config=TORTOISE_ORM)

    site_types = "风景名胜|公园广场|国家级景点|纪念馆|寺庙道观|世界遗产|故居|博物馆"
    total_added = 0

    async with httpx.AsyncClient(timeout=30.0) as client:
        for city in CITIES:
            existing = await Site.filter(city__contains=city).count()
            if existing >= 60:
                print(f"跳过 {city}: 已有 {existing} 个景点")
                continue

            print(f"正在拉取 {city} 景点...")
            pois = await fetch_pois(client, city,
                keywords="旅游景点|风景名胜|著名景点",
                types=site_types, pages=4)

            added = 0
            for poi in pois:
                name = poi.get("name", "")
                if not name or len(name) < 2:
                    continue
                if await Site.filter(name=name, city__contains=city).exists():
                    continue

                lat, lng = parse_location(poi)
                rating = parse_rating(poi)
                recommend = int(poi.get("recommend", 0) or 0)

                # 介绍
                address = poi.get("address", "")
                ptype = poi.get("type", "").split(";")[0] if poi.get("type") else ""
                description = f"{poi.get('cityname', '')}著名景点。{address}。分类：{ptype}"
                description = description.strip()[:500]

                # 多图
                photos = poi.get("photos", [])
                image_url = photos[0].get("url", "") if photos else ""
                images = json.dumps([p.get("url", "") for p in photos[:3]], ensure_ascii=False) if photos else None

                # 新字段
                biz = poi.get("biz_ext", {})
                open_time = biz.get("opentime2") or None
                cost = biz.get("cost") or None
                tel = poi.get("tel") or None

                try:
                    await Site.create(
                        name=name,
                        city=poi.get("cityname", city),
                        description=description,
                        latitude=lat,
                        longitude=lng,
                        image_url=image_url,
                        images=images,
                        rating=rating,
                        recommend=recommend,
                        open_time=open_time,
                        tel=tel,
                        cost=cost,
                    )
                    added += 1
                except Exception as e:
                    pass

            total_added += added
            total = await Site.filter(city__contains=city).count()
            print(f"  {city}: +{added} 个 (总计 {total})")
            await asyncio.sleep(0.2)

    total = await Site.all().count()
    print(f"\n景点总计: {total}, 本次新增: {total_added}")
    await Tortoise.close_connections()


async def import_restaurants():
    """导入餐馆（含评分、人均消费、标签、电话、照片、坐标）"""
    await Tortoise.init(config=TORTOISE_ORM)

    food_types = "餐饮服务"
    total_added = 0

    async with httpx.AsyncClient(timeout=30.0) as client:
        for city in CITIES[:15]:  # 热门 15 城市
            existing = await Restaurant.filter(city=city).count()
            if existing >= 40:
                print(f"跳过 {city}: 已有 {existing} 个餐厅")
                continue

            print(f"正在拉取 {city} 餐厅...")
            pois = await fetch_pois(client, city,
                keywords="美食",
                types=food_types, pages=4)

            added = 0
            for poi in pois:
                name = poi.get("name", "")
                if not name or len(name) < 2:
                    continue
                if await Restaurant.filter(name=name, city__contains=city).exists():
                    continue

                rating = parse_rating(poi) or 0.0
                address = poi.get("address", "")[:255]
                lat, lng = parse_location(poi)

                biz = poi.get("biz_ext", {})
                cost = biz.get("cost") or None
                open_time = biz.get("opentime2") or biz.get("opentime") or None
                tag = (poi.get("tag") or "")[:500] or None
                tel = poi.get("tel") or None
                business_area = poi.get("business_area") or None

                # 照片
                photos = poi.get("photos", [])
                photos_json = json.dumps([p.get("url", "") for p in photos[:3]], ensure_ascii=False) if photos else None

                try:
                    await Restaurant.create(
                        name=name,
                        city=city,
                        address=address,
                        rating=rating,
                        latitude=lat,
                        longitude=lng,
                        cost=cost,
                        tag=tag,
                        open_time=open_time,
                        tel=tel,
                        photos=photos_json,
                        business_area=business_area,
                    )
                    added += 1
                except Exception:
                    pass

            total_added += added
            total = await Restaurant.filter(city=city).count()
            print(f"  {city}: +{added} 个餐厅 (总计 {total})")
            await asyncio.sleep(0.2)

    total = await Restaurant.all().count()
    print(f"\n餐厅总计: {total}, 本次新增: {total_added}")
    await Tortoise.close_connections()


if __name__ == "__main__":
    import sys
    arg = sys.argv[1] if len(sys.argv) > 1 else ""
    if arg == "food":
        asyncio.run(import_restaurants())
    elif arg == "all":
        asyncio.run(import_sites())
        asyncio.run(import_restaurants())
    else:
        asyncio.run(import_sites())
