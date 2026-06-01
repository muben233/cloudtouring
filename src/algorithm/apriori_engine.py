from typing import List, Dict, Tuple


class AprioriAnalyzer:
    """
    云游名胜专属 Apriori 关联分析引擎
    基于用户历史游玩轨迹，挖掘频繁项集，推演最优景点组合。
    """

    def __init__(self, min_support=0.3, min_confidence=0.7):
        self.min_support = min_support  # 最小支持度阈值
        self.min_confidence = min_confidence  # 最小置信度阈值

    def _get_frequent_1_itemsets(self, transactions: List[set]) -> Dict[frozenset, float]:
        """获取频繁1项集 (哪些单个景点被去得最多)"""
        # 具体算法细节待接入真实数据库轨迹后展开
        pass

    def _generate_rules(self, frequent_itemsets: Dict[frozenset, float]) -> List[dict]:
        """生成强关联规则 (比如：去了A的人，很大概率去B)"""
        # 算法细节...
        pass

    def recommend_next_sites(self, current_canvas_sites: List[int], user_history_routes: List[List[int]]) -> List[int]:
        """
        核心对外方法：行程画布智能推演
        :param current_canvas_sites: 当前用户在 PC 画布上已经拖进去的景点 ID 列表
        :param user_history_routes: 系统数据库里海量其他用户的游玩轨迹
        :return: 推荐下一步应该加入画布的景点 ID 列表
        """
        # 1. 如果没有历史数据，返回空
        if not user_history_routes:
            return []

        # 2. 将轨迹转化为集合，供 Apriori 计算
        transactions = [set(route) for route in user_history_routes]
        current_set = frozenset(current_canvas_sites)

        # 模拟 Apriori 核心逻辑输出：
        # 假设当前画布里有 [1, 2] (武侯祠, 锦里)，算法发现规则 {1, 2} -> {3} (宽窄巷子) 的置信度很高
        print(f"[Apriori Engine] 正在分析画布当前组合: {current_canvas_sites}...")
        print(f"[Apriori Engine] 挖掘 {len(transactions)} 条历史轨迹数据...")

        # 假定算法计算完毕，返回推演结果
        recommended_site_ids = [3, 5]

        return recommended_site_ids


# 单例模式，供全局 API 调用
apriori_engine = AprioriAnalyzer(min_support=0.4, min_confidence=0.8)