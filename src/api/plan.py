from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import Response
from src.schemas import CanvasState,PlanCreate,RouteRequest
from src.algorithm.apriori_engine import apriori_engine
from src.algorithm.route_optimizer import RouteOptimizer, split_days, DEFAULT_DURATIONS
from src.model import TravelPlan, User, Site, Restaurant
from src.deps import get_current_user
from src.setting import DEEPSEEK_API_KEY, DEEPSEEK_BASE_URL, DEEPSEEK_MODEL, AMAP_KEY
from pydantic import BaseModel, Field
from typing import Optional, List
import httpx
import asyncio
import json
import math
import io

from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn


router = APIRouter(prefix="/plan", tags=["行程画布与算法推演"])


@router.post("/recommend", summary="Apriori 智能路线推演")
async def recommend_next_sites(state: CanvasState):
    # 模拟数据库里的海量用户历史轨迹（未来我们会从真实的 TravelPlan 表里查）
    # 比如：用户A去了[1,2,3]，用户B去了[1,2,5]...
    mock_history_routes = [
        [1, 2, 3],
        [1, 2, 4],
        [2, 3, 5],
        [1, 2, 3, 5],
        [1, 4, 6]
    ]

    # 核心调用：把当前画布上的景点，扔给 Apriori 引擎去算！
    recommended_ids = apriori_engine.recommend_next_sites(
        current_canvas_sites=state.current_sites,
        user_history_routes=mock_history_routes
    )

    return {
        "code": 200,
        "message": "Apriori 推演完成！",
        "data": {
            "current_input": state.current_sites,
            "recommended_next_sites": recommended_ids
        }
    }


@router.post("/create", summary="保存 PC 桌面端行程画布 (需登录)")
async def create_travel_plan(
        plan_in: PlanCreate,
        current_user: User = Depends(get_current_user)  # 👈 核心：获取当前拿钥匙开门的人
):
    # 将前端传来的画布数据保存到数据库
    new_plan = await TravelPlan.create(
        user=current_user,
        title=plan_in.title,
        canvas_data=plan_in.canvas_data,
        is_public=plan_in.is_public
    )

    return {
        "code": 200,
        "message": "行程画布保存成功！",
        "data": {
            "plan_id": new_plan.id,
            "title": new_plan.title,
            "owner": current_user.username
        }
    }


@router.get("/my", summary="获取我的所有行程记录 (需登录)")
async def get_my_plans(current_user: User = Depends(get_current_user)):
    """
    只需带上 Token，后端自动通过 Token 识别用户，并查出该用户的所有行程
    """
    # 核心查询逻辑：去 TravelPlan 表里过滤出 user 是当前用户的所有记录
    # .order_by("-created_at") 的意思是按照创建时间倒序排（最新的在最前面）
    my_plans = await TravelPlan.filter(user=current_user).order_by("-created_at").all()

    plan_list = []
    for plan in my_plans:
        site_count = 0
        day_count = 0
        site_names = []
        day_groups = []
        if plan.canvas_data and "ordered_sites" in plan.canvas_data:
            ordered = plan.canvas_data["ordered_sites"]
            site_count = len(ordered)
            sites = await Site.filter(id__in=ordered[:5]).all()
            site_names = [s.name for s in sites]
            day_groups = plan.canvas_data.get("day_groups", [])
            day_count = len(day_groups) if day_groups else max(1, (site_count + 3) // 4)

        plan_list.append({
            "plan_id": plan.id,
            "title": plan.title,
            "is_public": plan.is_public,
            "site_count": site_count,
            "day_count": day_count,
            "day_groups": day_groups,
            "site_names": site_names,
            "created_at": plan.created_at.strftime("%Y-%m-%d %H:%M")
        })

    return {
        "code": 200,
        "message": "获取成功",
        "data": {
            "total": len(plan_list),  # 告诉前端一共几条数据
            "plans": plan_list
        }
    }

@router.delete("/{plan_id}", summary="删除指定行程")
async def delete_plan(plan_id: int, current_user: User = Depends(get_current_user)):
    plan = await TravelPlan.get_or_none(id=plan_id, user=current_user)
    if not plan:
        raise HTTPException(status_code=404, detail="行程不存在或无权删除")
    await plan.delete()
    return {"code": 200, "message": "行程已删除"}


@router.put("/{plan_id}/publish", summary="将行程公开到社区 (需登录)")
async def publish_plan(plan_id: int, current_user: User = Depends(get_current_user)):
    plan = await TravelPlan.get_or_none(id=plan_id, user=current_user)
    if not plan:
        raise HTTPException(status_code=404, detail="行程不存在或无权操作")
    plan.is_public = True
    await plan.save()
    return {"code": 200, "message": "行程已发布到社区"}


@router.get("/{plan_id}", summary="获取行程详情（仅限本人）")
async def get_plan_detail(
    plan_id: int,
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id, user=current_user)
    if not plan:
        raise HTTPException(status_code=404, detail="行程不存在或无权访问")

    site_details = []
    if plan.canvas_data and "ordered_sites" in plan.canvas_data:
        site_ids = plan.canvas_data["ordered_sites"]
        sites = await Site.filter(id__in=site_ids).all()
        site_map = {s.id: s.name for s in sites}
        site_details = [{"id": sid, "name": site_map.get(sid, f"景点{sid}")} for sid in site_ids]

    return {
        "code": 200,
        "data": {
            "plan_id": plan.id,
            "title": plan.title,
            "canvas_data": plan.canvas_data,
            "sites": site_details,
            "is_public": plan.is_public,
            "created_at": plan.created_at.strftime("%Y-%m-%d %H:%M"),
        }
    }


@router.post("/real_route", summary="获取真实的高德贴地导航路线")
async def get_real_route(req: RouteRequest):
    # 如果不到两个点，就没法连线
    if len(req.site_ids) < 2:
        return {"code": 200, "data": []}
        
    # 1. 去数据库把这几个景点的经纬度查出来
    sites = []
    for sid in req.site_ids:
        site = await Site.get_or_none(id=sid)
        if site and site.latitude and site.longitude:
            sites.append(site)
            
    if len(sites) < 2:
        return {"code": 200, "data": []}

    # 2. 分段呼叫高德 API（QPS 超限自动重试）
    full_path = []
    pair_results = []
    async with httpx.AsyncClient() as client:
        for i in range(len(sites) - 1):
            start = sites[i]
            end = sites[i+1]

            # 高德要求的格式是：经度,纬度
            origin = f"{start.longitude},{start.latitude}"
            destination = f"{end.longitude},{end.latitude}"

            # 调用驾车路线规划 API
            url = f"https://restapi.amap.com/v3/direction/driving?origin={origin}&destination={destination}&key={AMAP_KEY}&extensions=base"

            pair_ok = False
            pair_info = ""
            for attempt in range(3):
                try:
                    resp = await client.get(url)
                    res_json = resp.json()
                except Exception as e:
                    pair_info = f"HTTP_ERROR (attempt {attempt+1}): {e}"
                    await asyncio.sleep(1.0)
                    continue

                status = res_json.get("status", "?")
                infocode = res_json.get("infocode", "?")

                if status == "1":
                    paths = res_json.get("route", {}).get("paths", [])
                    if paths:
                        steps = paths[0].get("steps", [])
                        pair_count = 0
                        for step in steps:
                            polyline = step.get("polyline", "")
                            pts = polyline.split(";")
                            for pt in pts:
                                lng_str, lat_str = pt.split(",")
                                full_path.append({
                                    "latitude": float(lat_str),
                                    "longitude": float(lng_str)
                                })
                                pair_count += 1
                        pair_info = f"OK ({pair_count}pts)"
                        pair_ok = True
                        break
                    else:
                        pair_info = "NO_PATH"
                        pair_ok = True
                        break
                elif infocode == "10021":
                    pair_info = f"QPS_LIMIT (attempt {attempt+1})"
                    await asyncio.sleep(1.5)
                else:
                    pair_info = f"FAIL (status={status}, infocode={infocode})"
                    pair_ok = True
                    break

            pair_results.append(f"{start.name}→{end.name}: {pair_info}")

    # 打印整条路线的汇总日志
    print(f"[RealRoute] site_ids={req.site_ids} | pairs: {'; '.join(pair_results)} | total_points={len(full_path)}")

    return {
        "code": 200,
        "message": "真实贴地路径规划成功",
        "data": full_path
    }


class OptimizeRequest(BaseModel):
    site_ids: List[int] = Field(..., min_length=2, description="需要优化的景点ID列表")
    algorithm: str = Field("auto", description="算法选择: auto/dfs/genetic/sa")
    split_by_day: bool = Field(False, description="是否智能分天")
    days: int = Field(1, ge=1, le=10, description="分天时的总天数")


@router.post("/optimize", summary="路线顺序智能优化 (DFS/遗传/模拟退火)")
async def optimize_route(req: OptimizeRequest):
    """三种算法自动优化景点游览顺序 + 可选的智能分天"""
    # 1. 查询景点信息
    sites = await Site.filter(id__in=req.site_ids).all()
    if len(sites) < 2:
        return {"code": 400, "message": "至少需要2个景点"}

    # 保持请求的 ID 顺序
    id_order = {sid: i for i, sid in enumerate(req.site_ids)}
    ordered_sites = sorted(sites, key=lambda s: id_order.get(s.id, 999))

    n = len(ordered_sites)
    site_names = [s.name for s in ordered_sites]

    # 2. 构建距离 & 耗时矩阵
    dist_matrix = [[0.0] * n for _ in range(n)]
    dur_matrix = [[0.0] * n for _ in range(n)]
    matrix_source = "高德实时"

    async with httpx.AsyncClient(timeout=60.0) as client:
        for i in range(n):
            for j in range(n):
                if i == j:
                    continue
                si, sj = ordered_sites[i], ordered_sites[j]
                if not si.longitude or not sj.longitude:
                    # 降级：Haversine 直线距离
                    dist_matrix[i][j] = haversine_dist(si.latitude or 0, si.longitude or 0,
                                                        sj.latitude or 0, sj.longitude or 0)
                    dur_matrix[i][j] = dist_matrix[i][j] / 40.0 * 60.0  # 估计 40km/h
                    continue

                origin = f"{si.longitude},{si.latitude}"
                dest = f"{sj.longitude},{sj.latitude}"
                resp = await client.get(
                    f"https://restapi.amap.com/v3/direction/driving?"
                    f"origin={origin}&destination={dest}&key={AMAP_KEY}&extensions=base"
                )
                data = resp.json()
                if data.get("status") == "1":
                    paths = data.get("route", {}).get("paths", [])
                    if paths:
                        dist_matrix[i][j] = float(paths[0].get("distance", 0)) / 1000.0
                        dur_matrix[i][j] = float(paths[0].get("duration", 0)) / 60.0
                    else:
                        dist_matrix[i][j] = 999.0
                        dur_matrix[i][j] = 999.0
                else:
                    matrix_source = "Haversine估算(高德不可用)"
                    dist_matrix[i][j] = haversine_dist(si.latitude or 0, si.longitude or 0,
                                                        sj.latitude or 0, sj.longitude or 0)
                    dur_matrix[i][j] = dist_matrix[i][j] / 40.0 * 60.0
                await asyncio.sleep(0.05)  # 控制 QPS

    # 3. 运行优化算法
    optimizer = RouteOptimizer(dist_matrix, dur_matrix)

    if req.algorithm == "dfs":
        result = optimizer.solve_dfs()
    elif req.algorithm == "genetic":
        result = optimizer.solve_genetic()
    elif req.algorithm == "sa":
        result = optimizer.solve_simulated_annealing()
    else:
        result = optimizer.auto_solve()

    # 4. 构建结果
    optimized_names = [site_names[i] for i in result.order]
    optimized_ids = [ordered_sites[i].id for i in result.order]

    # 计算原始顺序的代价
    original_dist = sum(
        dist_matrix[i][i+1] for i in range(n-1)
    ) if n > 1 else 0
    original_dur = sum(
        dur_matrix[i][i+1] for i in range(n-1)
    ) if n > 1 else 0

    response = {
        "code": 200,
        "message": f"优化完成！使用算法: {result.algorithm}",
        "data": {
            "algorithm": result.algorithm,
            "iterations": result.iterations,
            "matrix_source": matrix_source,
            "original": {
                "order": req.site_ids,
                "names": site_names,
                "distance_km": round(original_dist, 2),
                "duration_min": round(original_dur, 2),
            },
            "optimized": {
                "order": optimized_ids,
                "names": optimized_names,
                "distance_km": result.distance,
                "duration_min": result.duration,
                "improvement": f"{round((1 - result.distance / max(original_dist, 0.1)) * 100, 1)}%",
            },
        }
    }

    # 5. 智能分天
    if req.split_by_day and req.days > 1:
        # 估算每个景点的游览时长
        durations = []
        for s in ordered_sites:
            dur = 2.0  # 默认 2 小时
            for keyword, hours in DEFAULT_DURATIONS.items():
                if keyword in (s.name or ""):
                    dur = hours
                    break
            durations.append(dur)

        day_groups = split_days(result.order, durations,
                                max_hours_per_day=8.0 / req.days * req.days)
        day_details = []
        for d_idx, group in enumerate(day_groups):
            day_details.append({
                "day": d_idx + 1,
                "site_ids": [ordered_sites[i].id for i in group],
                "names": [site_names[i] for i in group],
            })

        response["data"]["day_split"] = {
            "total_days": len(day_details),
            "schedule": day_details,
        }

    return response


@router.get("/{plan_id}/export", summary="导出行程为 Word 文档")
async def export_plan(
    plan_id: int,
    budget: str = "中等",
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id, user=current_user)
    if not plan:
        raise HTTPException(status_code=404, detail="行程不存在或无权访问")

    # 解析画布数据
    ordered_sites = []
    day_groups = []
    restaurant_ids = []
    if plan.canvas_data:
        ordered_sites = plan.canvas_data.get("ordered_sites", [])
        day_groups = plan.canvas_data.get("day_groups", [])
        restaurant_ids = plan.canvas_data.get("restaurant_ids", [])

    if not ordered_sites:
        raise HTTPException(status_code=400, detail="行程中没有景点数据")

    # 查询所有景点详情
    sites = await Site.filter(id__in=ordered_sites).all()
    site_map = {s.id: s for s in sites}

    # 查询关联餐厅
    restaurant_map = {}
    if restaurant_ids:
        restaurants = await Restaurant.filter(id__in=restaurant_ids).all()
        restaurant_map = {r.id: r for r in restaurants}

    # 如果没有分天数据，按 3-4 个景点一组自动分天
    if not day_groups:
        day_groups = []
        chunk_size = 4
        for i in range(0, len(ordered_sites), chunk_size):
            day_groups.append(ordered_sites[i:i + chunk_size])

    # 规范化 day_groups：如果元素是 dict（保存的格式），提取 site_ids
    normalized_groups = []
    for g in day_groups:
        if isinstance(g, dict):
            normalized_groups.append(g.get("site_ids", []))
        else:
            normalized_groups.append(g)
    day_groups = normalized_groups

    # 构建景点信息文本
    site_info_lines = []
    for sid in ordered_sites:
        s = site_map.get(sid)
        if s:
            site_info_lines.append(f"- {s.name}（{s.city}）：{s.description or '暂无简介'}")

    # 构建餐厅信息文本
    restaurant_text = ""
    if restaurant_map:
        restaurant_lines = []
        for rid in restaurant_ids:
            r = restaurant_map.get(rid)
            if r:
                parts = [f"{r.name}"]
                if r.cost:
                    parts.append(f"人均{r.cost}元")
                if r.tag:
                    parts.append(f"{r.tag}")
                if r.rating and r.rating > 0:
                    parts.append(f"评分{r.rating}")
                restaurant_lines.append(" | ".join(parts))
        if restaurant_lines:
            restaurant_text = "\n".join(f"- {line}" for line in restaurant_lines)

    # 构建每日行程摘要
    daily_summary_lines = []
    for d_idx, group in enumerate(day_groups):
        names = [site_map.get(sid).name if site_map.get(sid) else f"景点{sid}" for sid in group]
        daily_summary_lines.append(f"第{d_idx+1}天：{' → '.join(names)}")

    daily_text = "\n".join(daily_summary_lines)
    site_text = "\n".join(site_info_lines)

    # 调用 AI 生成内容
    prompt = f"""你是一位资深旅行规划师。请根据以下行程信息，为这份旅行计划撰写专业内容。

【行程标题】
{plan.title}

【每日行程安排】
{daily_text}

【景点详情】
{site_text}

{'【推荐餐厅】' if restaurant_text else ''}
{restaurant_text}

【预算档次】
{budget}

请生成一个 JSON 格式的输出（不要包含 markdown 标记），结构如下：
{{
  "overview": "行程概述（80-150字，概括整段旅程的亮点和特色）",
  "days": [
    {{
      "day": 1,
      "title": "第1天主题标题（6-10字）",
      "morning": "上午行程描述（含交通方式建议）",
      "afternoon": "下午行程描述",
      "evening": "晚上推荐（美食/夜景/休闲）"
    }}
  ],
  "budget_advice": {{
    "accommodation": "住宿建议（含价格区间）",
    "meals": "餐饮预算估算（每人每天约X元）",
    "transport": "交通方式建议及估算",
    "total_estimate": "人均总预算估算"
  }},
  "tips": ["实用贴士1", "贴士2", "贴士3"]
}}

注意：
1. 直接输出 JSON，不要加 ```json 标记
2. 描述要具体、实用，结合真实景点特点
3. 预算估算要合理，符合{budget}档次
4. 交通建议要结合景点间地理位置"""

    async with httpx.AsyncClient(timeout=90.0) as client:
        resp = await client.post(
            f"{DEEPSEEK_BASE_URL}/chat/completions",
            headers={
                "Authorization": f"Bearer {DEEPSEEK_API_KEY}",
                "Content-Type": "application/json",
            },
            json={
                "model": DEEPSEEK_MODEL,
                "messages": [
                    {"role": "system", "content": "你是一个专业的旅行规划 AI，只输出 JSON 格式数据，不要输出任何其他文字。"},
                    {"role": "user", "content": prompt}
                ],
                "max_tokens": 4096,
                "temperature": 0.7,
            }
        )

    if resp.status_code != 200:
        raise HTTPException(status_code=502, detail="AI 服务异常，请稍后重试")

    raw = resp.json()["choices"][0]["message"]["content"]

    try:
        ai_content = json.loads(raw)
    except json.JSONDecodeError:
        if "```json" in raw:
            raw = raw.split("```json")[1].split("```")[0]
        elif "```" in raw:
            raw = raw.split("```")[1].split("```")[0]
        try:
            ai_content = json.loads(raw.strip())
        except json.JSONDecodeError:
            raise HTTPException(status_code=500, detail="AI 生成内容解析失败")

    doc_bytes = build_docx(plan.title, day_groups, site_map, restaurant_map, restaurant_ids, ai_content, budget)
    return Response(
        content=doc_bytes,
        media_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )


def build_docx(
    title: str,
    day_groups: list,
    site_map: dict,
    restaurant_map: dict,
    restaurant_ids: list,
    ai_content: dict,
    budget: str,
) -> bytes:
    doc = Document()

    # 页面设置
    section = doc.sections[0]
    section.page_width = Cm(21)
    section.page_height = Cm(29.7)
    section.top_margin = Cm(2.5)
    section.bottom_margin = Cm(2.5)
    section.left_margin = Cm(2.5)
    section.right_margin = Cm(2.5)

    # 注册中文字体样式
    style = doc.styles["Normal"]
    style.font.name = "宋体"
    style.font.size = Pt(12)
    style.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
    style.paragraph_format.line_spacing = 1.5
    style.paragraph_format.space_after = Pt(6)

    heading1_style = doc.styles["Heading 1"]
    heading1_style.font.name = "黑体"
    heading1_style.font.size = Pt(18)
    heading1_style.font.color.rgb = RGBColor(0x00, 0x69, 0x5C)
    heading1_style.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")

    heading2_style = doc.styles["Heading 2"]
    heading2_style.font.name = "黑体"
    heading2_style.font.size = Pt(14)
    heading2_style.font.color.rgb = RGBColor(0x00, 0x69, 0x5C)
    heading2_style.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")

    # ═══════════ 封面 ═══════════
    for _ in range(6):
        doc.add_paragraph("")

    title_para = doc.add_paragraph()
    title_para.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = title_para.add_run(title)
    run.font.name = "黑体"
    run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
    run.font.size = Pt(26)
    run.font.color.rgb = RGBColor(0x00, 0x69, 0x5C)
    run.bold = True

    subtitle_para = doc.add_paragraph()
    subtitle_para.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = subtitle_para.add_run("景胜云游 · 智能旅行规划")
    run.font.name = "宋体"
    run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
    run.font.size = Pt(14)
    run.font.color.rgb = RGBColor(0x75, 0x75, 0x75)

    # 行程概述
    doc.add_page_break()
    doc.add_heading("行程概述", level=1)

    overview = ai_content.get("overview", "")
    if overview:
        p = doc.add_paragraph(overview)
        for run in p.runs:
            run.font.name = "宋体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
            run.font.size = Pt(12)

    budget_level = {"经济": "💰 经济实惠型", "中等": "💰💰 舒适品质型", "豪华": "💰💰💰 尊享奢华型"}
    p = doc.add_paragraph(f"预算档次：{budget_level.get(budget, budget)}")
    p.runs[0].font.name = "宋体"
    p.runs[0].element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")

    # ═══════════ 每日行程 ═══════════
    doc.add_page_break()
    doc.add_heading("每日行程", level=1)

    ai_days = ai_content.get("days", [])
    for d_idx, group in enumerate(day_groups):
        ai_day = ai_days[d_idx] if d_idx < len(ai_days) else {}

        doc.add_heading(f"第{d_idx + 1}天  {ai_day.get('title', '')}", level=2)

        # 景点列表表格
        table = doc.add_table(rows=1, cols=3)
        table.style = "Light Grid Accent 1"
        hdr = table.rows[0].cells
        hdr[0].text = "顺序"
        hdr[1].text = "景点名称"
        hdr[2].text = "简介"

        for s_idx, sid in enumerate(group):
            site = site_map.get(sid)
            if site:
                row = table.add_row()
                row.cells[0].text = str(s_idx + 1)
                row.cells[1].text = site.name
                row.cells[2].text = (site.description or "")[:80]

        doc.add_paragraph("")

        # 时段描述
        if ai_day.get("morning"):
            p = doc.add_paragraph()
            run = p.add_run("☀ 上午：")
            run.bold = True
            run.font.name = "黑体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
            run = p.add_run(ai_day["morning"])
            run.font.name = "宋体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")

        if ai_day.get("afternoon"):
            p = doc.add_paragraph()
            run = p.add_run("🌤 下午：")
            run.bold = True
            run.font.name = "黑体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
            run = p.add_run(ai_day["afternoon"])
            run.font.name = "宋体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")

        if ai_day.get("evening"):
            p = doc.add_paragraph()
            run = p.add_run("🌙 晚上：")
            run.bold = True
            run.font.name = "黑体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
            run = p.add_run(ai_day["evening"])
            run.font.name = "宋体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")

        doc.add_paragraph("")

    # ═══════════ 预算建议 ═══════════
    doc.add_page_break()
    doc.add_heading("预算建议", level=1)

    ba = ai_content.get("budget_advice", {})
    budget_items = [
        ("住宿", ba.get("accommodation", "")),
        ("餐饮", ba.get("meals", "")),
        ("交通", ba.get("transport", "")),
    ]
    for label, value in budget_items:
        if value:
            p = doc.add_paragraph()
            run = p.add_run(f"{label}：")
            run.bold = True
            run.font.name = "黑体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
            run = p.add_run(value)
            run.font.name = "宋体"
            run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")

    total = ba.get("total_estimate", "")
    if total:
        p = doc.add_paragraph()
        run = p.add_run("总预算估算：")
        run.bold = True
        run.font.name = "黑体"
        run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
        run.font.size = Pt(13)
        run = p.add_run(total)
        run.font.name = "宋体"
        run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
        run.font.size = Pt(13)

    # ═══════════ 行程餐厅 ═══════════
    if restaurant_ids and restaurant_map:
        doc.add_heading("行程餐厅", level=1)
        for rid in restaurant_ids:
            r = restaurant_map.get(rid)
            if r:
                p = doc.add_paragraph()
                run = p.add_run(f"🍽 {r.name}")
                run.bold = True
                run.font.name = "黑体"
                run.element.rPr.rFonts.set(qn("w:eastAsia"), "黑体")
                run.font.size = Pt(12)

                details = []
                if r.cost:
                    details.append(f"人均：{r.cost}元")
                if r.rating and r.rating > 0:
                    details.append(f"评分：{r.rating}")
                if r.tel:
                    details.append(f"电话：{r.tel}")
                if r.address:
                    details.append(f"地址：{r.address}")
                if r.open_time:
                    details.append(f"营业时间：{r.open_time}")

                for detail in details:
                    p = doc.add_paragraph(f"    {detail}")
                    p.paragraph_format.space_before = Pt(0)
                    p.paragraph_format.space_after = Pt(0)
                    for run in p.runs:
                        run.font.name = "宋体"
                        run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
                        run.font.size = Pt(10)

                # 标签
                if r.tag:
                    tag_display = " · ".join(r.tag.replace(";", ",").split(",")[:5])
                    p = doc.add_paragraph(f"    特色：{tag_display}")
                    p.paragraph_format.space_before = Pt(0)
                    for run in p.runs:
                        run.font.name = "宋体"
                        run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
                        run.font.size = Pt(10)

    # ═══════════ 旅行贴士 ═══════════
    tips = ai_content.get("tips", [])
    if tips:
        doc.add_heading("旅行贴士", level=1)
        for tip in tips:
            p = doc.add_paragraph(f"• {tip}", style="List Bullet")
            for run in p.runs:
                run.font.name = "宋体"
                run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
                run.font.size = Pt(11)

    # ═══════════ 页脚 ═══════════
    doc.add_paragraph("")
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = p.add_run("—— 景胜云游 Cloud Touring · 让每次旅行都值得铭记 ——")
    run.font.name = "宋体"
    run.element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
    run.font.size = Pt(10)
    run.font.color.rgb = RGBColor(0x9E, 0x9E, 0x9E)

    buf = io.BytesIO()
    doc.save(buf)
    return buf.getvalue()


def haversine_dist(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Haversine 距离（公里）"""
    R = 6371
    dlat = math.radians(lat2 - lat1)
    dlng = math.radians(lng2 - lng1)
    a = math.sin(dlat/2)**2 + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlng/2)**2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


class SmartPlanRequest(BaseModel):
    city: str = Field(..., description="目标城市，如：成都")
    days: int = Field(3, ge=1, le=10, description="旅行天数")
    budget: str = Field("中等", description="预算：经济/中等/豪华")
    style: List[str] = Field(default=["人文历史"], description="偏好类型：人文历史/自然风光/美食探店/休闲度假/亲子乐园")


@router.post("/smart", summary="全自动 AI 智能规划行程")
async def smart_plan(req: SmartPlanRequest):
    # 1. 查询目标城市的景点
    sites = await Site.filter(city__contains=req.city).all()
    if not sites:
        all_cities = {s.city for s in await Site.all()}
        return {
            "code": 404,
            "message": f"暂无「{req.city}」的景点数据",
            "data": {"available_cities": list(all_cities)}
        }

    site_list = "\n".join(
        f"- ID:{s.id} | {s.name} | {s.description or ''} | 坐标:({s.latitude},{s.longitude}) | 营业时间:{s.open_time or '未知'} | 门票:{s.cost or '未知'} | 评分:{s.rating or '-'}"
        for s in sites
    )

    # 2. 构建 Prompt
    style_text = "、".join(req.style)
    prompt = f"""你是一位资深旅行规划师。请根据以下条件，为用户生成一份详细的{req.city}{req.days}日游行程计划。

【用户偏好】
- 天数：{req.days}天
- 预算：{req.budget}
- 偏好：{style_text}

【可选景点】
{site_list}

请生成一个 JSON 格式的行程（不要包含 markdown 标记），结构如下：
{{
  "title": "行程标题",
  "overview": "行程概述（100字以内）",
  "days": [
    {{
      "day": 1,
      "title": "第1天主题",
      "site_ids": [景点ID列表，按游览顺序排列],
      "description": "该日行程描述（含交通建议、餐饮推荐）"
    }}
  ],
  "tips": ["实用贴士1", "贴士2"]
}}

注意：
1. 只使用上面列出的景点 ID
2. 每天安排 2-4 个景点，合理控制交通时间
3. 根据预算给出匹配的餐饮和住宿建议
4. 景点顺序必须考虑地理位置合理性
5. 必须检查营业时间：避开闭馆日，优先安排营业时间较短的景点在当天较早时段
6. 若景点营业时间标注"未知"或含"周一闭馆"等限制，需在 tips 中提醒用户
7. 高评分景点优先安排，门票价格需与预算匹配
8. 直接输出 JSON，不要加 ```json 标记"""

    # 3. 调用 DeepSeek
    async with httpx.AsyncClient(timeout=90.0) as client:
        resp = await client.post(
            f"{DEEPSEEK_BASE_URL}/chat/completions",
            headers={
                "Authorization": f"Bearer {DEEPSEEK_API_KEY}",
                "Content-Type": "application/json",
            },
            json={
                "model": DEEPSEEK_MODEL,
                "messages": [
                    {"role": "system", "content": "你是一个专业的旅行规划 AI，只输出 JSON 格式数据，不要输出任何其他文字。"},
                    {"role": "user", "content": prompt}
                ],
                "max_tokens": 8192,
                "temperature": 0.8,
            }
        )

    if resp.status_code != 200:
        return {"code": 500, "message": f"AI 服务异常: {resp.status_code}"}

    raw = resp.json()["choices"][0]["message"]["content"]

    # 4. 解析 DeepSeek 返回的 JSON
    try:
        plan = json.loads(raw)
    except json.JSONDecodeError:
        # 尝试从 markdown 中提取 JSON
        if "```json" in raw:
            raw = raw.split("```json")[1].split("```")[0]
        elif "```" in raw:
            raw = raw.split("```")[1].split("```")[0]
        try:
            plan = json.loads(raw.strip())
        except json.JSONDecodeError:
            return {"code": 500, "message": "AI 生成内容解析失败", "data": {"raw": raw[:500]}}

    # 5. 校验并补全景点信息
    all_site_ids = set()
    for day in plan.get("days", []):
        for sid in day.get("site_ids", []):
            all_site_ids.add(sid)

    site_map = {}
    for s in sites:
        if s.id in all_site_ids:
            site_map[s.id] = {"id": s.id, "name": s.name, "city": s.city}

    return {
        "code": 200,
        "message": "AI 智能规划完成！",
        "data": {
            "title": plan.get("title", f"{req.city}{req.days}日游"),
            "overview": plan.get("overview", ""),
            "days": plan.get("days", []),
            "tips": plan.get("tips", []),
            "site_map": site_map,
        }
    }