"""
批量补评分：按城市拉取高德 POI，一次性匹配所有缺评分的景点
用法: python -m src.patch_ratings
"""
import asyncio
import httpx
import time
from tortoise import Tortoise
from src.setting import TORTOISE_ORM, AMAP_KEY
from src.model import Site

SITE_TYPES = "风景名胜|公园广场|国家级景点|纪念馆|寺庙道观|世界遗产|故居|博物馆"


async def fetch_pois(client: httpx.AsyncClient, city: str):
    """拉取一个城市的所有高德 POI"""
    results = {}
    for page in range(1, 5):
        resp = await client.get("https://restapi.amap.com/v3/place/text", params={
            "key": AMAP_KEY,
            "keywords": "旅游景点|风景名胜",
            "city": city,
            "types": SITE_TYPES,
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
        for p in pois:
            name = p.get("name", "")
            biz = p.get("biz_ext", {})
            r = biz.get("rating")
            if r and name:
                try:
                    results[name] = float(r)
                except (ValueError, TypeError):
                    pass
        if len(pois) < 25:
            break
        await asyncio.sleep(0.1)
    return results


async def patch():
    await Tortoise.init(config=TORTOISE_ORM)

    cities = await Site.filter(rating__isnull=True).values_list("city", flat=True)
    cities = sorted(set(c for c in cities if c))
    print(f"涉及城市: {len(cities)}")

    total_patched = 0
    async with httpx.AsyncClient(timeout=30.0) as client:
        for ci, city in enumerate(cities):
            print(f"[{ci+1}/{len(cities)}] 拉取 {city} 评分数据...")
            rating_map = await fetch_pois(client, city)
            if not rating_map:
                print(f"  -> 未获取到 POI 数据")
                continue

            sites = await Site.filter(city__contains=city, rating__isnull=True).all()
            patched = 0
            for s in sites:
                r = rating_map.get(s.name)
                if r is not None:
                    s.rating = r
                    await s.save()
                    patched += 1

            total_patched += patched
            print(f"  -> 匹配 {patched}/{len(sites)}")
            await asyncio.sleep(0.15)

    total = await Site.all().count()
    with_r = await Site.filter(rating__not_isnull=True).count()
    print(f"\n完成: 补评分 {total_patched}，现在有评分 {with_r}/{total}")
    await Tortoise.close_connections()


if __name__ == "__main__":
    start = time.time()
    asyncio.run(patch())
    print(f"耗时: {time.time() - start:.0f}s")
