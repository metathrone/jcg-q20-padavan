<!DOCTYPE html>
<html>
<head>
<title><#Web_Title#> - Cloudflared</title>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8">
<meta http-equiv="Pragma" content="no-cache">
<meta http-equiv="Expires" content="-1">

<link rel="shortcut icon" href="images/favicon.ico">
<link rel="icon" href="images/favicon.png">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/bootstrap.min.css">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/main.css">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/engage.itoggle.css">

<script type="text/javascript" src="/jquery.js"></script>
<script type="text/javascript" src="/bootstrap/js/bootstrap.min.js"></script>
<script type="text/javascript" src="/bootstrap/js/engage.itoggle.min.js"></script>
<script type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/general.js"></script>
<script type="text/javascript" src="/client_function.js"></script>
<script type="text/javascript" src="/itoggle.js"></script>
<script type="text/javascript" src="/popup.js"></script>
<script type="text/javascript" src="/help.js"></script>
<script type="text/javascript" src="/help_b.js"></script>
<script>
var $j = jQuery.noConflict();
<% cloudflared_status(); %>
<% login_state_hook(); %>

$j(document).ready(function() {
	init_itoggle('cloudflared_enable', change_cloudflared_enable);
	$j("#tab_cloudflared_cfg, #tab_cloudflared_log").click(function() {
		var newHash = $j(this).attr('href').toLowerCase();
		showTab(newHash);
		return false;
	});
});

function initial() {
	show_banner(2);
	show_menu(5, 17, 0);
	showmenu();
	fill_status(cloudflared_status());
	show_footer();
	change_cloudflared_enable(1);
	showTab(window.location.hash.toLowerCase() || '#cfg');
}

function showmenu() {
	showhide_div('allink', found_app_aliddns());
	showhide_div('zelink', found_app_zerotier());
	showhide_div('ddlink', found_app_ddnsto());
	showhide_div('wiink', found_app_wireguard());
}

function fill_status(status_code) {
	var stext = "Unknown";
	if (status_code == 0)
		stext = "<#Stopped#>";
	else if (status_code == 1)
		stext = "<#Running#>";
	$("cloudflared_status").innerHTML = '<span class="label label-' + (status_code != 0 ? 'success' : 'warning') + '">' + stext + '</span>';
}

var arrHashes = ["cfg", "log"];
function showTab(curHash) {
	var obj = $('tab_cloudflared_' + curHash.slice(1));
	if (obj == null || obj.style.display == 'none')
		curHash = '#cfg';
	for (var i = 0; i < arrHashes.length; i++) {
		if (curHash == ('#' + arrHashes[i])) {
			$j('#tab_cloudflared_' + arrHashes[i]).parents('li').addClass('active');
			$j('#wnd_cloudflared_' + arrHashes[i]).show();
		} else {
			$j('#wnd_cloudflared_' + arrHashes[i]).hide();
			$j('#tab_cloudflared_' + arrHashes[i]).parents('li').removeClass('active');
		}
	}
	window.location.hash = curHash;
}

function applyRule() {
	showLoading();
	document.form.action_mode.value = " Apply ";
	document.form.current_page.value = "/Advanced_cloudflared.asp";
	document.form.next_page.value = "";
	document.form.submit();
}

function done_validating(action) {
	refreshpage();
}

function change_cloudflared_enable(mflag) {
	var enabled = $('cloudflared_enable_1').checked;
	document.form.updatecloudflared.value = enabled ? "重启服务" : "在线更新至内存";
}

function button_updatecloudflared() {
	var enabled = $('cloudflared_enable_1').checked;
	var actionMode = enabled ? ' Restartcloudflared ' : ' Updatecloudflared ';
	$j.post('/apply.cgi', {
		'action_mode': actionMode
	}).always(function() {
		setTimeout(function() { location.reload(); }, 2000);
	});
}

function clearLog() {
	$j.post('/apply.cgi', {
		'action_mode': ' ClearcfdLog ',
		'next_host': 'Advanced_cloudflared.asp#log'
	}).always(function() {
		setTimeout(function() { location.reload(); }, 1000);
	});
}
</script>
</head>

<body onload="initial();" onunLoad="return unload_body();">
<div id="Loading" class="popup_bg"></div>

<div class="wrapper">
	<div class="container-fluid" style="padding-right: 0px">
		<div class="row-fluid">
			<div class="span3"><center><div id="logo"></div></center></div>
			<div class="span9"><div id="TopBanner"></div></div>
		</div>
	</div>

	<iframe name="hidden_frame" id="hidden_frame" src="" width="0" height="0" frameborder="0"></iframe>

	<form method="post" name="form" id="ruleForm" action="/start_apply.htm" target="hidden_frame">
	<input type="hidden" name="current_page" value="Advanced_cloudflared.asp">
	<input type="hidden" name="next_page" value="">
	<input type="hidden" name="next_host" value="">
	<input type="hidden" name="sid_list" value="CLOUDFLARED;">
	<input type="hidden" name="group_id" value="">
	<input type="hidden" name="action_mode" value="">
	<input type="hidden" name="action_script" value="">

	<div class="container-fluid">
		<div class="row-fluid">
			<div class="span3">
				<div class="well sidebar-nav side_nav" style="padding: 0px;">
					<ul id="mainMenu" class="clearfix"></ul>
					<ul class="clearfix">
						<li><div id="subMenu" class="accordion"></div></li>
					</ul>
				</div>
			</div>

			<div class="span9">
				<div class="row-fluid">
					<div class="span12">
						<div class="box well grad_colour_dark_blue">
							<h2 class="box_head round_top"><#menu5_30#> - Cloudflared Tunnel</h2>
							<div class="round_bottom">
								<div>
									<ul class="nav nav-tabs" style="margin-bottom: 10px;">
										<li id="allink" style="display:none"><a href="Advanced_aliddns.asp"><#menu5_23_1#></a></li>
										<li id="zelink" style="display:none"><a href="Advanced_zerotier.asp"><#menu5_32_1#></a></li>
										<li id="ddlink" style="display:none"><a href="Advanced_ddnsto.asp"><#menu5_34_1#></a></li>
										<li id="wiink" style="display:none"><a href="Advanced_wireguard.asp"><#menu5_35_1#></a></li>
										<li class="active"><a id="tab_cloudflared_cfg" href="#cfg">Cloudflared 设置</a></li>
										<li><a id="tab_cloudflared_log" href="#log">运行日志</a></li>
									</ul>
								</div>

								<div id="wnd_cloudflared_cfg" class="row-fluid">
									<div id="tabMenu" class="submenuBlock"></div>
									<div class="alert alert-info" style="margin: 10px;">
										Cloudflare Zero Trust Tunnel 客户端（固件已内置 <code>/usr/bin/cloudflared</code>，日志存放于内存 <code>/tmp/cloudflared.log</code> 零闪存磨损）。<br>
										前往 <a href="https://one.dash.cloudflare.com/" target="_blank">Cloudflare Zero Trust 控制台</a> 创建 Tunnel 获取 Token，直接粘贴 Token 或完整参数即可运行。<br>
										当前内置/运行版本：<b><% nvram_get_x("", "cloudflared_ver"); %></b>
									</div>

									<table width="100%" cellpadding="4" cellspacing="0" class="table">
										<tr>
											<th width="30%"><#running_status#></th>
											<td id="cloudflared_status"></td>
											<td></td>
										</tr>
										<tr>
											<th>启用 Cloudflared</th>
											<td>
												<div class="main_itoggle">
													<div id="cloudflared_enable_on_of">
														<input type="checkbox" id="cloudflared_enable_fake" <% nvram_match_x("", "cloudflared_enable", "1", "value=1 checked"); %><% nvram_match_x("", "cloudflared_enable", "0", "value=0"); %> />
													</div>
												</div>
												<div style="position: absolute; margin-left: -10000px;">
													<input type="radio" value="1" name="cloudflared_enable" id="cloudflared_enable_1" class="input" onClick="change_cloudflared_enable(1);" <% nvram_match_x("", "cloudflared_enable", "1", "checked"); %> /><#checkbox_Yes#>
													<input type="radio" value="0" name="cloudflared_enable" id="cloudflared_enable_0" class="input" onClick="change_cloudflared_enable(1);" <% nvram_match_x("", "cloudflared_enable", "0", "checked"); %> /><#checkbox_No#>
												</div>
											</td>
											<td>
												<input class="btn btn-success" style="width:150px" type="button" name="updatecloudflared" value="重启服务" onclick="button_updatecloudflared()" />
											</td>
										</tr>
										<tr>
											<th>Tunnel Token / 启动参数</th>
											<td colspan="2">
												<textarea maxlength="2024" class="input" name="cloudflared_cmd" id="cloudflared_cmd" placeholder="eyJh...（可直接粘贴 Token，或填完整参数如：tunnel --no-autoupdate --edge-ip-version auto run --token eyJh...）" style="width: 92%; height: 60px; resize: vertical;"><% nvram_get_x("", "cloudflared_cmd"); %></textarea>
												<br><span style="color:#888;">支持直接填入 <code>eyJ</code> 开头的 Tunnel Token，脚本会自动补全 <code>tunnel --no-autoupdate run --token</code> 参数。</span>
											</td>
										</tr>
										<tr>
											<th>可执行文件路径</th>
											<td colspan="2">
												<input type="text" maxlength="256" class="input" name="cloudflared_bin" id="cloudflared_bin" style="width: 320px;" placeholder="/usr/bin/cloudflared" value="<% nvram_get_x("", "cloudflared_bin"); %>" />
												<br><span style="color:#888;">默认使用固件内置的 <code>/usr/bin/cloudflared</code>（无需额外下载）。</span>
											</td>
										</tr>
										<tr>
											<td colspan="3" style="border-top: 0 none;">
												<br />
												<center><input class="btn btn-primary" style="width: 219px" type="button" value="<#CTL_apply#>" onclick="applyRule()" /></center>
											</td>
										</tr>
									</table>
								</div>

								<div id="wnd_cloudflared_log" style="display:none">
									<table width="100%" cellpadding="4" cellspacing="0" class="table">
										<tr>
											<td colspan="2" style="border-top: 0 none; padding-bottom: 0px;">
												<textarea rows="21" class="span12" style="height:377px; font-family:'Courier New', Courier, mono; font-size:13px;" readonly="readonly" wrap="off" id="textarea"><% nvram_dump("cloudflared.log",""); %></textarea>
											</td>
										</tr>
										<tr>
											<td width="50%" style="text-align: left;">
												<input type="button" onClick="location.reload()" value="刷新日志" class="btn btn-primary" style="width: 160px">
											</td>
											<td width="50%" style="text-align: right;">
												<input type="button" onClick="clearLog();" value="清空日志" class="btn btn-info" style="width: 160px">
											</td>
										</tr>
									</table>
								</div>

							</div>
						</div>
					</div>
				</div>
			</div>
		</div>
	</div>
	</form>
	<div id="footer"></div>
</div>
</body>
</html>
