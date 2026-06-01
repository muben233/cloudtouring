from pydantic import BaseModel, Field
from typing import List

# 定义前端发来【注册请求】时，必须要有的数据格式
class UserRegister(BaseModel):
    # 用户名必填，长度在 3 到 50 之间
    username: str = Field(..., min_length=3, max_length=50, description="用户名")
    # 密码必填，长度不能少于 4 位
    password: str = Field(..., min_length=4, description="登录密码")

class UserLogin(BaseModel):
    username: str = Field(..., description="用户名")
    password: str = Field(..., description="登录密码")

class CanvasState(BaseModel):
    # 前端 PC 桌面上，用户当前已经拖拽进去的景点 ID 列表
    current_sites: List[int] = Field(..., description="当前画布中已选的景点ID列表，例如 [1, 2]")

class PlanCreate(BaseModel):
    title: str = Field(..., max_length=100, description="行程计划标题，如：成都五日深度游")
    canvas_data: dict = Field(..., description="PC端画布的 JSON 数据，包含景点坐标和连线")
    is_public: bool = Field(default=False, description="是否公开到社区分享")

class ReviewCreate(BaseModel):
    site_id: int = Field(..., description="你要评价的景点ID")
    content: str = Field(..., min_length=5, description="评价内容（至少5个字）")
    rating: int = Field(default=5, ge=1, le=5, description="评分（1到5星）")

class RouteRequest(BaseModel):
    site_ids: List[int] = Field(..., description="需要进行路线规划的景点ID列表")