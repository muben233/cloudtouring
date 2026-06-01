from fastapi import APIRouter, Query, HTTPException
from pydantic import BaseModel
from src.model import Site
from typing import Optional, List

router = APIRouter(prefix="/site", tags=["景点大动脉与地图数据"])


class BatchRequest(BaseModel):
    ids: List[int]


@router.post("/batch", summary="根据 ID 列表批量查询景点")
async def get_sites_by_ids(req: BatchRequest):
    sites = await Site.filter(id__in=req.ids).all()
    return {"code": 200, "data": [_site_detail(s) for s in sites]}


@router.get("/cities", summary="获取所有可用城市列表（轻量级）")
async def get_cities():
    """直接从数据库查不重复城市名，供前端下拉选择"""
    sites = await Site.all().values_list("city", flat=True)
    cities = sorted(set(s for s in sites if s))
    return {"code": 200, "data": cities}


@router.post("/init_mock", summary="【开发者工具】一键导入全国核心景点")
async def init_mock_data():
    """只有在数据库为空时才执行，一键注入带经纬度的真实测试数据"""
    count = await Site.all().count()
    if count > 0:
        return {"message": f"数据库里已经有 {count} 个景点啦，不需要重复导入！"}

    # 包含真实经纬度的数据，这是你们 PC 桌面端地图“同屏交互”的灵魂
    mock_sites = [
        {"name": "故宫博物院", "city": "北京", "description": "世界五大宫之首，明清两代皇家宫殿。", "latitude": 39.9163,
         "longitude": 116.3971},
        {"name": "八达岭长城", "city": "北京", "description": "不到长城非好汉，中国古代伟大的防御工程。",
         "latitude": 40.3596, "longitude": 115.9995},
        {"name": "秦始皇兵马俑", "city": "西安", "description": "世界第八大奇迹，感受大秦帝国的雄风。",
         "latitude": 34.3841, "longitude": 109.2785},
        {"name": "武侯祠", "city": "成都", "description": "三国圣地，纪念诸葛亮与刘备的祠庙。", "latitude": 30.6450,
         "longitude": 104.0481},
        {"name": "大熊猫繁育研究基地", "city": "成都", "description": "近距离接触国宝大熊猫的最佳去处。",
         "latitude": 30.7328, "longitude": 104.1438},
    ]

    for s in mock_sites:
        await Site.create(**s)

    return {"code": 200, "message": "大动脉打通！成功注入 5 个全国核心景点数据！"}


@router.get("/list", summary="获取景点列表 (支持按城市模糊搜索)")
async def get_site_list(
        # Query(None) 表示这个参数是可选的，如果不传就查全部
        city: Optional[str] = Query(None, description="要搜索的城市名，如：成都")
):
    """供前端 PC 软件侧边栏列表和地图点位调用的核心接口"""
    # 构建基础查询器
    query = Site.all()

    # 如果前端传了城市名字，就进行“模糊匹配”
    if city:
        query = query.filter(city__contains=city)

    # 查出结果
    sites = await query

    # 格式化成前端最舒服的 JSON 结构
    result = []
    for s in sites:
        result.append(_site_detail(s))

    return {
        "code": 200,
        "message": "获取景点成功",
        "total": len(result),
        "data": result
    }


@router.get("/search", summary="全局搜索景点（模糊匹配）")
async def search_sites(
    keyword: str = Query(..., min_length=1, description="搜索关键词"),
    limit: int = Query(8, ge=1, le=50, description="返回数量"),
    loose: bool = Query(False, description="宽松模式：返回更多但匹配度降低"),
):
    """模糊搜索：先精确匹配名称，再搜城市，宽松模式下搜描述"""
    results = []

    # 1. 名称包含关键词（精确匹配）
    by_name = await Site.filter(name__contains=keyword).limit(limit).all()
    for s in by_name:
        results.append(_to_result(s, "名称匹配"))

    # 2. 城市包含关键词
    if len(results) < limit:
        by_city = await Site.filter(city__contains=keyword).exclude(
            id__in=[r["id"] for r in results]
        ).limit(limit - len(results)).all()
        for s in by_city:
            results.append(_to_result(s, "城市匹配"))

    # 3. 宽松模式：描述包含关键词
    if loose and len(results) < limit * 2:
        by_desc = await Site.filter(description__contains=keyword).exclude(
            id__in=[r["id"] for r in results]
        ).limit(limit * 2 - len(results)).all()
        for s in by_desc:
            results.append(_to_result(s, "描述匹配"))

    return {
        "code": 200,
        "data": {
            "keyword": keyword,
            "total": len(results),
            "loose": loose,
            "results": results,
        }
    }


def _site_detail(s: Site) -> dict:
    return {
        "id": s.id,
        "name": s.name,
        "city": s.city,
        "description": s.description,
        "image_url": s.image_url,
        "images": s.images,
        "rating": s.rating,
        "recommend": s.recommend,
        "open_time": s.open_time,
        "tel": s.tel,
        "cost": s.cost,
        "location": {"latitude": s.latitude, "longitude": s.longitude},
    }

def _to_result(site: Site, match_type: str) -> dict:
    return {
        "id": site.id,
        "name": site.name,
        "city": site.city,
        "description": site.description[:80] if site.description else "",
        "image_url": site.image_url,
        "images": site.images,
        "rating": site.rating,
        "recommend": site.recommend,
        "open_time": site.open_time,
        "tel": site.tel,
        "cost": site.cost,
        "match_type": match_type,
        "location": {"latitude": site.latitude, "longitude": site.longitude},
    }


@router.get("/{site_id}", summary="获取景点详情（完整描述）")
async def get_site_detail(site_id: int):
    site = await Site.get_or_none(id=site_id)
    if not site:
        raise HTTPException(status_code=404, detail="景点不存在")
    return {"code": 200, "data": _site_detail(site)}